//go:build windows

package main

import (
	"fmt"
	"os"
	"os/exec"
	"strings"
	"sync"
	"syscall"
	"time"
	"unsafe"

	"golang.org/x/sys/windows/registry"
)

var (
	k32             = syscall.NewLazyDLL("kernel32.dll")
	pSetPriority    = k32.NewProc("SetPriorityClass")
	pGetCurrentProc = k32.NewProc("GetCurrentProcess")
	pPowerStatus    = k32.NewProc("GetSystemPowerStatus")
)

const idlePriorityClass = 0x00000040

// Run at idle priority so the agent can never slow the PC down.
func lowerPriority() {
	h, _, _ := pGetCurrentProc.Call()
	pSetPriority.Call(h, idlePriorityClass)
}

type sysPower struct {
	ACLineStatus        byte
	BatteryFlag         byte
	BatteryLifePercent  byte
	SystemStatusFlag    byte
	BatteryLifeTime     uint32
	BatteryFullLifeTime uint32
}

func battWindows(s *Status) {
	var p sysPower
	r, _, _ := pPowerStatus.Call(uintptr(unsafe.Pointer(&p)))
	if r == 0 || p.BatteryFlag == 128 || p.BatteryLifePercent > 100 {
		return // no battery / unknown
	}
	s.Battery = int(p.BatteryLifePercent)
	s.Charging = p.ACLineStatus == 1
}

// no console window flashing up when the agent runs a helper such as nvidia-smi
func hideWindow(c *exec.Cmd) {
	c.SysProcAttr = &syscall.SysProcAttr{HideWindow: true, CreationFlags: 0x08000000} // CREATE_NO_WINDOW
}

// ACPI thermal zones through the Windows performance counters (no admin needed).
// These are usually board/chassis sensors, not the CPU cores.
var (
	pdh            = syscall.NewLazyDLL("pdh.dll")
	pPdhOpenQuery  = pdh.NewProc("PdhOpenQueryW")
	pPdhAddEnglish = pdh.NewProc("PdhAddEnglishCounterW")
	pPdhCollect    = pdh.NewProc("PdhCollectQueryData")
	pPdhGetArray   = pdh.NewProc("PdhGetFormattedCounterArrayW")
	pPdhClose      = pdh.NewProc("PdhCloseQuery")
	tzMu           sync.Mutex
	tzAt           time.Time
	tzVal          []Temp
)

type pdhItem struct {
	Name   *uint16
	Status uint32
	_      uint32
	Value  float64
}

func readThermalZones() []Temp {
	tzMu.Lock()
	defer tzMu.Unlock()
	if time.Since(tzAt) < 5*time.Second {
		return tzVal
	}
	tzAt = time.Now()
	tzVal = nil
	var q uintptr
	if r, _, _ := pPdhOpenQuery.Call(0, 0, uintptr(unsafe.Pointer(&q))); r != 0 {
		return nil
	}
	defer pPdhClose.Call(q)
	path, _ := syscall.UTF16PtrFromString(`\Thermal Zone Information(*)\Temperature`)
	var c uintptr
	if r, _, _ := pPdhAddEnglish.Call(q, uintptr(unsafe.Pointer(path)), 0, uintptr(unsafe.Pointer(&c))); r != 0 {
		return nil
	}
	if r, _, _ := pPdhCollect.Call(q); r != 0 {
		return nil
	}
	var size, count uint32
	const fmtDouble = 0x200
	pPdhGetArray.Call(c, fmtDouble, uintptr(unsafe.Pointer(&size)), uintptr(unsafe.Pointer(&count)), 0) // PDH_MORE_DATA: asks for the size
	if size == 0 {
		return nil
	}
	buf := make([]byte, size)
	if r, _, _ := pPdhGetArray.Call(c, fmtDouble, uintptr(unsafe.Pointer(&size)), uintptr(unsafe.Pointer(&count)), uintptr(unsafe.Pointer(&buf[0]))); r != 0 {
		return nil
	}
	items := unsafe.Slice((*pdhItem)(unsafe.Pointer(&buf[0])), int(count))
	for _, it := range items {
		kelvin := it.Value
		if it.Status != 0 || kelvin < 200 || kelvin > 450 {
			continue
		}
		name := syscall.UTF16ToString(unsafe.Slice(it.Name, strlen16(it.Name)+1)) // e.g. "_tz.tz00"
		name = strings.TrimPrefix(strings.TrimLeft(strings.ToLower(name), `\`), "_tz.")
		tzVal = append(tzVal, Temp{"Board (ACPI) " + name, kelvin - 273.15})
	}
	return tzVal
}

func strlen16(p *uint16) int {
	n := 0
	for *(*uint16)(unsafe.Add(unsafe.Pointer(p), n*2)) != 0 && n < 63 {
		n++
	}
	return n
}

// ---- start with Windows: HKCU\...\Run (per user, no admin rights needed) ----
const runKey = `Software\Microsoft\Windows\CurrentVersion\Run`
const runName = "PCWatchAgent"

func autostartEnabled() bool {
	k, err := registry.OpenKey(registry.CURRENT_USER, runKey, registry.QUERY_VALUE)
	if err != nil {
		return false
	}
	defer k.Close()
	v, _, err := k.GetStringValue(runName)
	return err == nil && v != ""
}

func setAutostart(on bool) error {
	k, _, err := registry.CreateKey(registry.CURRENT_USER, runKey, registry.SET_VALUE)
	if err != nil {
		return err
	}
	defer k.Close()
	if !on {
		if err := k.DeleteValue(runName); err != nil && err != registry.ErrNotExist {
			return err
		}
		return nil
	}
	exe, err := os.Executable()
	if err != nil {
		return err
	}
	return k.SetStringValue(runName, `"`+exe+`"`)
}

func doInstall() {
	if err := setAutostart(true); err != nil {
		fmt.Println("could not enable start with Windows:", err)
		return
	}
	fmt.Println("PC Watch agent will now start when you sign in to Windows (you can switch this off from its tray icon).")
}

func doUninstall() {
	if err := setAutostart(false); err != nil {
		fmt.Println("could not disable start with Windows:", err)
		return
	}
	// older versions used a scheduled task; remove it if it exists
	_ = exec.Command("schtasks", "/Delete", "/TN", "pcwatch-agent", "/F").Run()
	fmt.Println("PC Watch agent will no longer start with Windows.")
}

// ---- message boxes and console (the Windows build is a GUI-subsystem program: no console window) ----
var (
	u32     = syscall.NewLazyDLL("user32.dll")
	pMsgBox = u32.NewProc("MessageBoxW")
	pAttach = k32.NewProc("AttachConsole")
)

const (
	mbYesNo     = 0x00000004
	mbIconInfo  = 0x00000040
	mbIconError = 0x00000010
	mbTopmost   = 0x00040000
	idYes       = 6
)

func msgBox(title, text string, flags uintptr) uintptr {
	t, _ := syscall.UTF16PtrFromString(title)
	m, _ := syscall.UTF16PtrFromString(text)
	r, _, _ := pMsgBox.Call(0, uintptr(unsafe.Pointer(m)), uintptr(unsafe.Pointer(t)), flags|mbTopmost)
	return r
}

func reportFatal(msg string) { msgBox("PC Watch agent", msg, mbIconError) }

func askYesNo(title, text string) bool { return msgBox(title, text, mbYesNo|mbIconInfo) == idYes }

// When started from a terminal (e.g. `pcwatch-agent -show`) print into that terminal.
func init() {
	if h, err := syscall.GetStdHandle(syscall.STD_OUTPUT_HANDLE); err == nil && h != 0 && h != syscall.InvalidHandle {
		return // output is already redirected somewhere (pipe/file): keep it
	}
	if r, _, _ := pAttach.Call(^uintptr(0)); r == 0 { // ATTACH_PARENT_PROCESS = -1
		return
	}
	if f, err := os.OpenFile("CONOUT$", os.O_WRONLY, 0); err == nil {
		os.Stdout, os.Stderr = f, f
	}
}

// OS name comes from gopsutil's host info on Windows.
func prettyOSName() string { return "" }

func isKernelThread(pid int32) bool { return false }
