//go:build windows

package main

import (
	"bufio"
	"encoding/base64"
	"encoding/json"
	"errors"
	"io"
	"math"
	"os/exec"
	"runtime"
	"strings"
	"sync"
	"syscall"
	"time"
	"unicode/utf16"
	"unsafe"

	"github.com/go-ole/go-ole"
	"github.com/shirou/gopsutil/v4/process"
)

// ---- volume per program: Core Audio sessions on the default speakers ----
var (
	iidSessionManager = ole.NewGUID("{77AA99A0-1BD6-484F-8BC7-2C654C9A9B6F}")
	iidSessionControl = ole.NewGUID("{BFB7FF88-7239-4FC9-8FA2-07C950BE9C6D}")
	iidSimpleVolume   = ole.NewGUID("{87CE5498-68D6-44E5-9215-6DA47EF883D8}")
)

func comQuery(obj uintptr, iid *ole.GUID) (uintptr, error) {
	var out uintptr
	err := comCall(obj, 0, uintptr(unsafe.Pointer(iid)), uintptr(unsafe.Pointer(&out)))
	return out, err
}

// eachSession calls f for every program that has a volume slider in the Windows mixer.
func eachSession(f func(key, name string, active bool, vol uintptr)) error {
	runtime.LockOSThread()
	defer runtime.UnlockOSThread()
	if err := ole.CoInitializeEx(0, ole.COINIT_MULTITHREADED); err == nil {
		defer ole.CoUninitialize()
	}
	enum, err := ole.CreateInstance(clsidEnumerator, iidEnumerator)
	if err != nil {
		return err
	}
	defer enum.Release()
	var dev, mgr, list uintptr
	if err := comCall(uintptr(unsafe.Pointer(enum)), vtGetDefault, 0, 1, uintptr(unsafe.Pointer(&dev))); err != nil {
		return errors.New("no audio device")
	}
	defer comCall(dev, vtRelease)
	if err := comCall(dev, vtActivate, uintptr(unsafe.Pointer(iidSessionManager)), 23, 0, uintptr(unsafe.Pointer(&mgr))); err != nil {
		return err
	}
	defer comCall(mgr, vtRelease)
	if err := comCall(mgr, 5 /* GetSessionEnumerator */, uintptr(unsafe.Pointer(&list))); err != nil {
		return err
	}
	defer comCall(list, vtRelease)
	var n int32
	if err := comCall(list, 3, uintptr(unsafe.Pointer(&n))); err != nil {
		return err
	}
	for i := int32(0); i < n; i++ {
		var ctl uintptr
		if comCall(list, 4, uintptr(i), uintptr(unsafe.Pointer(&ctl))) != nil {
			continue
		}
		sessionInfo(ctl, f)
		_ = comCall(ctl, vtRelease)
	}
	return nil
}

func sessionInfo(ctl uintptr, f func(key, name string, active bool, vol uintptr)) {
	c2, err := comQuery(ctl, iidSessionControl)
	if err != nil {
		return
	}
	defer comCall(c2, vtRelease)
	var state int32
	if comCall(c2, 3, uintptr(unsafe.Pointer(&state))) != nil || state == 2 /* expired */ {
		return
	}
	var key, name string
	// IsSystemSoundsSession answers S_OK (0) for yes and S_FALSE (1) for no
	vtbl := *(*uintptr)(unsafe.Pointer(c2))
	isSys := *(*uintptr)(unsafe.Pointer(vtbl + 15*unsafe.Sizeof(uintptr(0))))
	if hr, _, _ := syscall.SyscallN(isSys, c2); hr == 0 {
		key, name = "system", "System sounds"
	} else {
		var pid uint32
		if comCall(c2, 14, uintptr(unsafe.Pointer(&pid))) != nil || pid == 0 {
			return
		}
		p, err := process.NewProcess(int32(pid))
		if err != nil {
			return
		}
		exe, err := p.Name()
		if err != nil {
			return
		}
		key = strings.ToLower(exe)
		name = strings.TrimSuffix(exe, ".exe")
	}
	v, err := comQuery(ctl, iidSimpleVolume)
	if err != nil {
		return
	}
	defer comCall(v, vtRelease)
	f(key, name, state == 1, v)
}

func appVolumes() []AppVol {
	out := []AppVol{}
	at := map[string]int{}
	_ = eachSession(func(key, name string, active bool, v uintptr) {
		var level float32
		var mute int32
		if comCall(v, 4, uintptr(unsafe.Pointer(&level))) != nil {
			return
		}
		_ = comCall(v, 6, uintptr(unsafe.Pointer(&mute)))
		if i, ok := at[key]; ok { // one slider per program
			out[i].Active = out[i].Active || active
			return
		}
		at[key] = len(out)
		out = append(out, AppVol{Key: key, Name: name, Volume: int(math.Round(float64(level) * 100)), Muted: mute != 0, Active: active})
	})
	return out
}

func setAppVolume(key string, pct int) error {
	return eachSession(func(k, _ string, _ bool, v uintptr) {
		if k == key {
			_ = comCall(v, 3, uintptr(math.Float32bits(float32(pct)/100)), 0)
		}
	})
}

func toggleAppMute(key string) error {
	want := -1
	return eachSession(func(k, _ string, _ bool, v uintptr) {
		if k != key {
			return
		}
		if want < 0 {
			var m int32
			_ = comCall(v, 6, uintptr(unsafe.Pointer(&m)))
			want = 1 - int(m)
		}
		_ = comCall(v, 5, uintptr(want), 0)
	})
}

// ---- restart / shut down ----
func powerNow(action string) {
	flag := "/s"
	if action == "restart" {
		flag = "/r"
	}
	// /t 0 without /f: programs with unsaved work can still stop it
	c := exec.Command("shutdown", flag, "/t", "0")
	hideWindow(c)
	_ = c.Run()
}

// ---- is the screen locked ----
var (
	pOpenInputDesktop = u32.NewProc("OpenInputDesktop")
	pCloseDesktop     = u32.NewProc("CloseDesktop")
	pUserObjectInfo   = u32.NewProc("GetUserObjectInformationW")
)

func pcLocked() bool {
	h, _, _ := pOpenInputDesktop.Call(0, 0, 0x0001 /* DESKTOP_READOBJECTS */)
	if h == 0 {
		return true // the secure desktop cannot be opened
	}
	defer pCloseDesktop.Call(h)
	var name [64]uint16
	var need uint32
	r, _, _ := pUserObjectInfo.Call(h, 2 /* UOI_NAME */, uintptr(unsafe.Pointer(&name[0])), unsafe.Sizeof(name), uintptr(unsafe.Pointer(&need)))
	return r != 0 && !strings.EqualFold(syscall.UTF16ToString(name[:]), "Default")
}

// ---- notifications: a hidden PowerShell reads the Windows notification list on request ----
const noteScript = `
[Console]::OutputEncoding = [Text.Encoding]::UTF8
Add-Type -AssemblyName System.Runtime.WindowsRuntime
$as = ([System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object { $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation` + "`" + `1' })[0]
function Await($op, $type) { $t = $as.MakeGenericMethod($type).Invoke($null, @($op)); $null = $t.Wait(4000); $t.Result }
$null = [Windows.UI.Notifications.Management.UserNotificationListener,Windows.UI.Notifications,ContentType=WindowsRuntime]
$null = [Windows.UI.Notifications.UserNotification,Windows.UI.Notifications,ContentType=WindowsRuntime]
$null = [Windows.UI.Notifications.KnownNotificationBindings,Windows.UI.Notifications,ContentType=WindowsRuntime]
$l = [Windows.UI.Notifications.Management.UserNotificationListener]::Current
while ($null -ne [Console]::In.ReadLine()) {
  $o = @{ error = ''; list = @() }
  try {
    if ([string]$l.GetAccessStatus() -ne 'Allowed') { $o.error = 'Windows does not allow notification access (Settings > Privacy > Notifications)' }
    else {
      $r = Await ($l.GetNotificationsAsync([Windows.UI.Notifications.NotificationKinds]::Toast)) ([System.Collections.Generic.IReadOnlyList[Windows.UI.Notifications.UserNotification]])
      $o.list = @($r | Sort-Object CreationTime -Descending | Select-Object -First 20 | ForEach-Object {
        $n = $_; $app = ''; $texts = @()
        try { $app = [string]$n.AppInfo.DisplayInfo.DisplayName } catch {}
        try { $texts = @($n.Notification.Visual.GetBinding([Windows.UI.Notifications.KnownNotificationBindings]::ToastGeneric).GetTextElements() | ForEach-Object { [string]$_.Text }) } catch {}
        @{ id = $n.Id; app = $app; title = [string]($texts | Select-Object -First 1); body = [string](($texts | Select-Object -Skip 1) -join ' '); at = $n.CreationTime.ToUnixTimeSeconds() }
      })
    }
  } catch { $o.error = 'Could not read notifications' }
  [Console]::Out.WriteLine(($o | ConvertTo-Json -Compress -Depth 4))
}
`

var (
	nhMu   sync.Mutex
	nhAt   time.Time
	nhBusy bool
	nhCmd  *exec.Cmd
	nhIn   io.WriteCloser
	nhOut  *bufio.Reader
)

func refreshNotes() {
	nhMu.Lock()
	defer nhMu.Unlock()
	if nhBusy || time.Since(nhAt) < 2*time.Second {
		return
	}
	nhBusy = true
	go askNotes()
}

func startNotes() error {
	u := utf16.Encode([]rune(noteScript))
	b := make([]byte, len(u)*2)
	for i, v := range u {
		b[i*2], b[i*2+1] = byte(v), byte(v>>8)
	}
	c := exec.Command("powershell.exe", "-NoProfile", "-NonInteractive", "-EncodedCommand", base64.StdEncoding.EncodeToString(b))
	hideWindow(c)
	in, err := c.StdinPipe()
	if err != nil {
		return err
	}
	out, err := c.StdoutPipe()
	if err != nil {
		return err
	}
	if err := c.Start(); err != nil {
		return err
	}
	nhCmd, nhIn, nhOut = c, in, bufio.NewReader(out)
	return nil
}

func askNotes() {
	var err error
	if nhCmd == nil {
		err = startNotes()
	}
	var reply struct {
		Error string `json:"error"`
		List  []Note `json:"list"`
	}
	if err == nil {
		_, err = io.WriteString(nhIn, "\n")
	}
	if err == nil {
		cmd := nhCmd
		t := time.AfterFunc(20*time.Second, func() { _ = cmd.Process.Kill() })
		var line string
		line, err = nhOut.ReadString('\n')
		t.Stop()
		if err == nil {
			err = json.Unmarshal([]byte(line), &reply)
		}
	}
	if err != nil {
		if nhCmd != nil {
			_ = nhCmd.Process.Kill()
			_ = nhCmd.Wait()
			nhCmd = nil
		}
		reply.Error = "Could not read notifications"
	}
	setNotes(reply.List, reply.Error)
	nhMu.Lock()
	nhAt, nhBusy = time.Now(), false
	nhMu.Unlock()
}
