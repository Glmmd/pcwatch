//go:build windows

package main

// Laptop panels are set through WMI, external monitors over the display cable (DDC/CI).

import (
	"errors"
	"math"
	"runtime"
	"sort"
	"strconv"
	"strings"
	"syscall"
	"time"
	"unsafe"

	"github.com/go-ole/go-ole"
	"github.com/go-ole/go-ole/oleutil"
)

var (
	dxva2                = syscall.NewLazyDLL("dxva2.dll")
	pPhysicalCount       = dxva2.NewProc("GetNumberOfPhysicalMonitorsFromHMONITOR")
	pPhysicalMonitors    = dxva2.NewProc("GetPhysicalMonitorsFromHMONITOR")
	pGetBrightness       = dxva2.NewProc("GetMonitorBrightness")
	pSetBrightness       = dxva2.NewProc("SetMonitorBrightness")
	pDestroyPhysical     = dxva2.NewProc("DestroyPhysicalMonitor")
	pEnumDisplayMonitors = u32.NewProc("EnumDisplayMonitors")
	pGetMonitorInfo      = u32.NewProc("GetMonitorInfoW")
	pEnumDisplayDevices  = u32.NewProc("EnumDisplayDevicesW")

	foundMonitors []uintptr
	// a callback can never be freed, so there is exactly one
	monitorCallback = syscall.NewCallback(func(m, _, _, _ uintptr) uintptr {
		foundMonitors = append(foundMonitors, m)
		return 1
	})

	ddcLast = map[string]int{} // last good reading, for a monitor that misses one
)

type physicalMonitor struct {
	h    uintptr
	desc [128]uint16
}

type monitorInfo struct {
	cb            uint32
	monitor, work [4]int32
	flags         uint32
	device        [32]uint16
}

type displayDevice struct {
	cb     uint32
	name   [32]uint16
	str    [128]uint16
	flags  uint32
	id     [128]uint16
	regKey [128]uint16
}

// monitorKey reduces both Windows spellings of a monitor's id to "MODEL#INSTANCE":
// \\?\DISPLAY#MODEL#INSTANCE#{guid}  and  DISPLAY\MODEL\INSTANCE_0
func monitorKey(s string) string {
	p := strings.Split(strings.ReplaceAll(s, `\`, "#"), "#")
	for i := range p {
		if strings.HasSuffix(p[i], "DISPLAY") && i+2 < len(p) {
			return strings.ToUpper(p[i+1] + "#" + strings.TrimSuffix(p[i+2], "_0"))
		}
	}
	return strings.ToUpper(s)
}

type cableMonitor struct {
	key    string
	number int // the N of \\.\DISPLAYN
	h      uintptr
}

// eachMonitor calls f for every monitor on the desktop. The handle is only valid during the call.
func eachMonitor(f func(m cableMonitor)) {
	foundMonitors = foundMonitors[:0]
	pEnumDisplayMonitors.Call(0, 0, monitorCallback, 0)
	for _, hm := range foundMonitors {
		var mi monitorInfo
		mi.cb = uint32(unsafe.Sizeof(mi))
		if r, _, _ := pGetMonitorInfo.Call(hm, uintptr(unsafe.Pointer(&mi))); r == 0 {
			continue
		}
		var dd displayDevice
		dd.cb = uint32(unsafe.Sizeof(dd))
		if r, _, _ := pEnumDisplayDevices.Call(uintptr(unsafe.Pointer(&mi.device[0])), 0, uintptr(unsafe.Pointer(&dd)), 1 /* interface name */); r == 0 {
			continue
		}
		var n uint32
		if r, _, _ := pPhysicalCount.Call(hm, uintptr(unsafe.Pointer(&n))); r == 0 || n == 0 {
			continue
		}
		list := make([]physicalMonitor, n)
		if r, _, _ := pPhysicalMonitors.Call(hm, uintptr(n), uintptr(unsafe.Pointer(&list[0]))); r == 0 {
			continue
		}
		num, _ := strconv.Atoi(strings.TrimPrefix(syscall.UTF16ToString(mi.device[:]), `\\.\DISPLAY`))
		f(cableMonitor{key: monitorKey(syscall.UTF16ToString(dd.id[:])), number: num, h: list[0].h})
		for _, p := range list {
			pDestroyPhysical.Call(p.h)
		}
	}
}

// ddcRange asks a monitor for its brightness, trying again because the cable protocol drops messages.
func ddcRange(h uintptr) (lo, cur, hi uint32, ok bool) {
	for try := 0; try < 3; try++ {
		r, _, _ := pGetBrightness.Call(h, uintptr(unsafe.Pointer(&lo)), uintptr(unsafe.Pointer(&cur)), uintptr(unsafe.Pointer(&hi)))
		if r != 0 && hi > lo {
			return lo, cur, hi, true
		}
		time.Sleep(50 * time.Millisecond)
	}
	return 0, 0, 0, false
}

// eachWMI runs a query in root\wmi and calls f for every result.
func eachWMI(query string, f func(o *ole.IDispatch)) error {
	runtime.LockOSThread()
	defer runtime.UnlockOSThread()
	if err := ole.CoInitializeEx(0, ole.COINIT_MULTITHREADED); err == nil {
		defer ole.CoUninitialize()
	}
	unk, err := oleutil.CreateObject("WbemScripting.SWbemLocator")
	if err != nil {
		return err
	}
	defer unk.Release()
	loc, err := unk.QueryInterface(ole.IID_IDispatch)
	if err != nil {
		return err
	}
	defer loc.Release()
	sv, err := oleutil.CallMethod(loc, "ConnectServer", nil, `root\wmi`)
	if err != nil {
		return err
	}
	defer sv.Clear()
	rv, err := oleutil.CallMethod(sv.ToIDispatch(), "ExecQuery", query)
	if err != nil {
		return err
	}
	defer rv.Clear()
	// a PC without a laptop panel fails here with "not supported": there is simply nothing to list
	return oleutil.ForEach(rv.ToIDispatch(), func(v *ole.VARIANT) error {
		o := v.ToIDispatch()
		defer o.Release()
		f(o)
		return nil
	})
}

func wmiString(o *ole.IDispatch, name string) string {
	v, err := oleutil.GetProperty(o, name)
	if err != nil {
		return ""
	}
	defer v.Clear()
	return v.ToString()
}

// panels returns the brightness of every screen Windows itself can dim, by monitor key.
func panels() map[string]int {
	out := map[string]int{}
	_ = eachWMI("SELECT * FROM WmiMonitorBrightness", func(o *ole.IDispatch) {
		v, err := oleutil.GetProperty(o, "CurrentBrightness")
		if err != nil {
			return
		}
		defer v.Clear()
		out[monitorKey(wmiString(o, "InstanceName"))] = int(v.Val & 0xff)
	})
	return out
}

// monitorNames maps monitor keys to the names the monitors give themselves.
func monitorNames() map[string]string {
	out := map[string]string{}
	_ = eachWMI("SELECT * FROM WmiMonitorID", func(o *ole.IDispatch) {
		v, err := oleutil.GetProperty(o, "UserFriendlyName")
		if err != nil {
			return
		}
		defer v.Clear()
		a := v.ToArray()
		if a == nil {
			return
		}
		var b strings.Builder
		for _, c := range a.ToValueArray() { // character codes, padded with zeros
			if n, ok := c.(int32); ok && n > 0 {
				b.WriteRune(rune(n))
			}
		}
		out[monitorKey(wmiString(o, "InstanceName"))] = b.String()
	})
	return out
}

func readScreens() []Screen {
	inside := panels()
	names := monitorNames()
	type numbered struct {
		Screen
		n int
	}
	var all []numbered
	eachMonitor(func(m cableMonitor) {
		level, isPanel := inside[m.key]
		name := names[m.key]
		if isPanel {
			name = "Laptop screen"
		} else {
			lo, cur, hi, ok := ddcRange(m.h)
			switch {
			case ok:
				level = int(math.Round(float64(cur-lo) * 100 / float64(hi-lo)))
				ddcLast[m.key] = level
			default:
				last, seen := ddcLast[m.key]
				if !seen {
					return // no brightness control, or switched off in the monitor's menu
				}
				level = last
			}
		}
		all = append(all, numbered{Screen{ID: m.key, Name: clean(name, 40), Level: level}, m.number})
	})
	sort.Slice(all, func(a, b int) bool { return all[a].n < all[b].n })
	out := []Screen{}
	for _, s := range all {
		out = append(out, s.Screen)
	}
	return out
}

func writeScreen(id string, pct int) error {
	if _, isPanel := panels()[id]; isPanel {
		done := false
		var fail error
		err := eachWMI("SELECT * FROM WmiMonitorBrightnessMethods", func(o *ole.IDispatch) {
			if monitorKey(wmiString(o, "InstanceName")) != id {
				return
			}
			v, e := oleutil.CallMethod(o, "WmiSetBrightness", int32(1), int32(pct))
			if e != nil {
				fail = e
				return
			}
			v.Clear()
			done = true
		})
		if done {
			return nil
		}
		if err == nil {
			err = fail
		}
		if err == nil {
			err = errors.New("Windows would not change the brightness")
		}
		return err
	}
	ok := false
	eachMonitor(func(m cableMonitor) {
		if m.key != id {
			return
		}
		lo, _, hi, got := ddcRange(m.h)
		if !got {
			return
		}
		v := lo + uint32(math.Round(float64(hi-lo)*float64(pct)/100))
		for try := 0; try < 3 && !ok; try++ {
			r, _, _ := pSetBrightness.Call(m.h, uintptr(v))
			ok = r != 0
		}
	})
	if !ok {
		return errors.New("the monitor did not answer")
	}
	ddcLast[id] = pct
	return nil
}
