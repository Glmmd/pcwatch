//go:build windows

package main

import (
	"bufio"
	"encoding/base64"
	"encoding/json"
	"errors"
	"fmt"
	"golang.org/x/sys/windows"
	"io"
	"log"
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
)

// ---- volume and microphone: Core Audio (IAudioEndpointVolume) ----
var (
	clsidEnumerator = ole.NewGUID("{BCDE0395-E52F-467C-8E3D-C4579291692E}")
	iidEnumerator   = ole.NewGUID("{A95664D2-9614-4F35-A746-DE8DB63617E6}")
	iidEndpointVol  = ole.NewGUID("{5CDF2C82-841E-4546-9722-0CF74078229A}")
)

const (
	vtRelease         = 2
	vtGetDefault      = 4 // IMMDeviceEnumerator::GetDefaultAudioEndpoint
	vtActivate        = 3 // IMMDevice::Activate
	vtSetVolumeScalar = 7
	vtGetVolumeScalar = 9
	vtSetMute         = 14
	vtGetMute         = 15
)

func comCall(obj uintptr, method int, args ...uintptr) error {
	vtbl := *(*uintptr)(unsafe.Pointer(obj))
	fn := *(*uintptr)(unsafe.Pointer(vtbl + uintptr(method)*unsafe.Sizeof(uintptr(0))))
	hr, _, _ := syscall.SyscallN(fn, append([]uintptr{obj}, args...)...)
	if int32(hr) < 0 {
		return ole.NewError(hr)
	}
	return nil
}

// withEndpoint runs f on the default speaker (mic=false) or microphone (mic=true).
func withEndpoint(mic bool, f func(ep uintptr) error) error {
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
	flow := uintptr(0) // eRender
	if mic {
		flow = 1 // eCapture
	}
	var dev, ep uintptr
	if err := comCall(uintptr(unsafe.Pointer(enum)), vtGetDefault, flow, 1, uintptr(unsafe.Pointer(&dev))); err != nil {
		return errors.New("no audio device")
	}
	defer comCall(dev, vtRelease)
	if err := comCall(dev, vtActivate, uintptr(unsafe.Pointer(iidEndpointVol)), 23 /* CLSCTX_ALL */, 0, uintptr(unsafe.Pointer(&ep))); err != nil {
		return err
	}
	defer comCall(ep, vtRelease)
	return f(ep)
}

func audioState() Audio {
	var a Audio
	_ = withEndpoint(false, func(ep uintptr) error {
		var v float32
		var m int32
		if err := comCall(ep, vtGetVolumeScalar, uintptr(unsafe.Pointer(&v))); err != nil {
			return err
		}
		_ = comCall(ep, vtGetMute, uintptr(unsafe.Pointer(&m)))
		a.OK, a.Volume, a.Muted = true, int(math.Round(float64(v)*100)), m != 0
		return nil
	})
	_ = withEndpoint(true, func(ep uintptr) error {
		var m int32
		if err := comCall(ep, vtGetMute, uintptr(unsafe.Pointer(&m))); err != nil {
			return err
		}
		a.MicOK, a.MicMuted = true, m != 0
		return nil
	})
	return a
}

func setVolume(pct int) error {
	return withEndpoint(false, func(ep uintptr) error {
		// the float is the 2nd argument; Go's Windows syscall also loads it into XMM1
		return comCall(ep, vtSetVolumeScalar, uintptr(math.Float32bits(float32(pct)/100)), 0)
	})
}

func toggleMute(mic bool) error {
	return withEndpoint(mic, func(ep uintptr) error {
		var m int32
		if err := comCall(ep, vtGetMute, uintptr(unsafe.Pointer(&m))); err != nil {
			return err
		}
		return comCall(ep, vtSetMute, uintptr(1-m), 0)
	})
}

// ---- keys ----
var pKeybd = u32.NewProc("keybd_event")

var vkNames = map[string]byte{
	"ctrl": 0x11, "shift": 0x10, "alt": 0x12, "win": 0x5B, "super": 0x5B, "enter": 0x0D, "tab": 0x09,
	"esc": 0x1B, "space": 0x20, "backspace": 0x08, "delete": 0x2E, "insert": 0x2D, "home": 0x24, "end": 0x23,
	"pageup": 0x21, "pagedown": 0x22, "left": 0x25, "up": 0x26, "right": 0x27, "down": 0x28, "printscreen": 0x2C,
}

var extendedVK = map[byte]bool{0x5B: true, 0x2E: true, 0x2D: true, 0x24: true, 0x23: true, 0x21: true, 0x22: true, 0x25: true, 0x26: true, 0x27: true, 0x28: true, 0x2C: true}

func vk(name string) (byte, bool) {
	if v, ok := vkNames[name]; ok {
		return v, true
	}
	if len(name) == 1 {
		c := name[0]
		if c >= 'a' && c <= 'z' {
			return c - 32, true
		}
		if c >= '0' && c <= '9' {
			return c, true
		}
	}
	if len(name) >= 2 && name[0] == 'f' {
		n := 0
		for _, c := range name[1:] {
			if c < '0' || c > '9' {
				return 0, false
			}
			n = n*10 + int(c-'0')
		}
		if n >= 1 && n <= 24 {
			return byte(0x6F + n), true
		}
	}
	return 0, false
}

func press(code byte, up bool) {
	var f uintptr
	if extendedVK[code] || code >= 0xAD && code <= 0xB3 {
		f |= 1 // KEYEVENTF_EXTENDEDKEY
	}
	if up {
		f |= 2
	}
	pKeybd.Call(uintptr(code), 0, f, 0)
}

func sendKeys(combo string) error {
	var codes []byte
	for _, p := range strings.Split(strings.ToLower(combo), "+") {
		c, ok := vk(strings.TrimSpace(p))
		if !ok {
			return errors.New("unknown key " + p)
		}
		codes = append(codes, c)
	}
	for _, c := range codes {
		press(c, false)
	}
	for i := len(codes) - 1; i >= 0; i-- {
		press(codes[i], true)
	}
	return nil
}

func mediaKey(k string) error {
	code := map[string]byte{"next": 0xB0, "prev": 0xB1, "playpause": 0xB3}[k]
	// Ask the player that the phone shows; fall back to the keyboard media key if there is none.
	if npAsk(k).OK {
		return nil
	}
	press(code, false)
	press(code, true)
	return nil
}

// ---- launching ----
// The agent runs at idle priority; programs it starts must not inherit that.
const normalPriority = 0x00000020

func launch(target string, args []string) error {
	if target == "" {
		return errors.New("no program set in deck.json")
	}
	path, err := exec.LookPath(target)
	if err != nil {
		return errors.New(target + " was not found on this PC")
	}
	c := exec.Command(path, args...)
	c.SysProcAttr = &syscall.SysProcAttr{CreationFlags: normalPriority}
	if l := strings.ToLower(path); strings.HasSuffix(l, ".cmd") || strings.HasSuffix(l, ".bat") {
		c.SysProcAttr.HideWindow = true // e.g. VS Code's "code.cmd" launcher
	}
	if err := c.Start(); err != nil {
		return err
	}
	go c.Wait()
	return nil
}

func openURL(u string) error {
	c := exec.Command("rundll32", "url.dll,FileProtocolHandler", u)
	c.SysProcAttr = &syscall.SysProcAttr{CreationFlags: normalPriority}
	if err := c.Start(); err != nil {
		return err
	}
	go c.Wait()
	return nil
}

func lockPC() error {
	if r, _, e := u32.NewProc("LockWorkStation").Call(); r == 0 {
		return e
	}
	return nil
}

// Windows refuses to sleep for a process that hasn't switched on its "shut down the system"
// privilege; it is there for a normal user, but off until asked for.
func allowSleep() error {
	var t windows.Token
	if err := windows.OpenProcessToken(windows.CurrentProcess(), windows.TOKEN_ADJUST_PRIVILEGES|windows.TOKEN_QUERY, &t); err != nil {
		return err
	}
	defer t.Close()
	p := windows.Tokenprivileges{PrivilegeCount: 1}
	p.Privileges[0].Attributes = windows.SE_PRIVILEGE_ENABLED
	name, _ := windows.UTF16PtrFromString("SeShutdownPrivilege")
	if err := windows.LookupPrivilegeValue(nil, name, &p.Privileges[0].Luid); err != nil {
		return err
	}
	return windows.AdjustTokenPrivileges(t, false, &p, 0, nil, nil)
}

func sleepPC() error {
	if err := allowSleep(); err != nil {
		return fmt.Errorf("Windows did not allow sleep: %w", err)
	}
	go func() {
		time.Sleep(700 * time.Millisecond) // let the phone get its answer first
		if r, _, e := syscall.NewLazyDLL("powrprof.dll").NewProc("SetSuspendState").Call(0, 0, 0); r&0xff == 0 {
			log.Printf("sleep failed: %v", e)
		}
	}()
	return nil
}

func linuxTerminal() string { return "" }

// ---- now playing ----
// Windows exposes the current track only through WinRT, so one hidden PowerShell process is kept
// while a phone is watching: it answers one JSON line for every line written to it.
const npScript = `
[Console]::OutputEncoding = [Text.Encoding]::UTF8
Add-Type -AssemblyName System.Runtime.WindowsRuntime
$as = ([System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object { $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation` + "`" + `1' })[0]
function Await($op, $type) { $t = $as.MakeGenericMethod($type).Invoke($null, @($op)); $null = $t.Wait(2000); $t.Result }
$mt = [Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager,Windows.Media.Control,ContentType=WindowsRuntime]
$pt = [Windows.Media.Control.GlobalSystemMediaTransportControlsSessionMediaProperties,Windows.Media.Control,ContentType=WindowsRuntime]
$mgr = Await ($mt::RequestAsync()) $mt
while ($null -ne ($c = [Console]::In.ReadLine())) {
  $o = @{ ok = $false; title = ''; artist = ''; playing = $false; pos = 0; dur = 0 }
  try {
    $s = $mgr.GetCurrentSession()
    if ($s) {
      $done = $true
      if ($c -eq 'playpause') { $done = Await ($s.TryTogglePlayPauseAsync()) ([bool]) }
      elseif ($c -eq 'next') { $done = Await ($s.TrySkipNextAsync()) ([bool]) }
      elseif ($c -eq 'prev') { $done = Await ($s.TrySkipPreviousAsync()) ([bool]) }
      if ($c) { Start-Sleep -Milliseconds 300 }
      $p = Await ($s.TryGetMediaPropertiesAsync()) $pt
      $o = @{ ok = $true; title = [string]$p.Title; artist = [string]$p.Artist; playing = ($s.GetPlaybackInfo().PlaybackStatus.ToString() -eq 'Playing'); pos = 0; dur = 0 }
      try {
        $t = $s.GetTimelineProperties()
        $pos = $t.Position.TotalSeconds
        if ($o.playing) { $pos += ([DateTimeOffset]::Now - $t.LastUpdatedTime).TotalSeconds }
        $o.dur = [int]$t.EndTime.TotalSeconds
        if ($o.dur -gt 0) { $o.pos = [int][Math]::Max(0, [Math]::Min($pos, $o.dur)) }
      } catch {}
      if (-not $done) { $o.ok = $false }
    }
  } catch {}
  [Console]::Out.WriteLine(($o | ConvertTo-Json -Compress))
}
`

var (
	npMu   sync.Mutex
	npPipe sync.Mutex // one question to the helper at a time
	npLast Media
	npAt   time.Time
	npIn   io.WriteCloser
	npOut  *bufio.Reader
	npCmd  *exec.Cmd
	npBusy bool
)

func npStart() error {
	u := utf16.Encode([]rune(npScript))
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
	npCmd, npIn, npOut = c, in, bufio.NewReader(out)
	return nil
}

// mediaState never blocks a request: it returns the last answer and refreshes in the background.
func mediaState() Media {
	npMu.Lock()
	defer npMu.Unlock()
	if !npBusy && time.Since(npAt) > 700*time.Millisecond {
		npBusy = true
		go npAsk("")
	}
	return npLast
}

// npAsk sends one line to the helper ("" = just report, or playpause/next/prev) and remembers the answer.
func npAsk(command string) Media {
	npPipe.Lock()
	defer npPipe.Unlock()
	var m Media
	var err error
	if npCmd == nil {
		err = npStart()
	}
	if err == nil {
		_, err = io.WriteString(npIn, command+"\n")
	}
	if err == nil {
		var line string
		cmd := npCmd
		t := time.AfterFunc(10*time.Second, func() { _ = cmd.Process.Kill() })
		line, err = npOut.ReadString('\n')
		t.Stop()
		if err == nil {
			err = json.Unmarshal([]byte(line), &m)
		}
	}
	if err != nil && npCmd != nil {
		_ = npCmd.Process.Kill()
		_ = npCmd.Wait()
		npCmd = nil
	}
	npMu.Lock()
	npLast, npAt, npBusy = m, time.Now(), false
	npMu.Unlock()
	return m
}
