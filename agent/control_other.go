//go:build !windows

package main

// Linux controls use what a normal desktop already has: PipeWire/PulseAudio tools for sound,
// MPRIS over D-Bus for media players, loginctl/systemctl for lock and sleep.
// Typing keys needs one of ydotool (works on Wayland), wtype or xdotool (X11).

import (
	"errors"
	"os"
	"os/exec"
	"strconv"
	"strings"
	"time"

	"github.com/godbus/dbus/v5"
)

func have(p string) bool { _, err := exec.LookPath(p); return err == nil }

func out(name string, args ...string) (string, error) {
	b, err := exec.Command(name, args...).Output()
	return strings.TrimSpace(string(b)), err
}

func target(mic bool) (wp, pa, kind string) {
	if mic {
		return "@DEFAULT_AUDIO_SOURCE@", "@DEFAULT_SOURCE@", "source"
	}
	return "@DEFAULT_AUDIO_SINK@", "@DEFAULT_SINK@", "sink"
}

func readAudio(mic bool) (vol int, muted, ok bool) {
	wp, pa, kind := target(mic)
	if have("wpctl") {
		s, err := out("wpctl", "get-volume", wp) // "Volume: 0.45 [MUTED]"
		f := strings.Fields(s)
		if err != nil || len(f) < 2 {
			return
		}
		v, err := strconv.ParseFloat(f[1], 64)
		return int(v*100 + 0.5), strings.Contains(s, "MUTED"), err == nil
	}
	v, err := out("pactl", "get-"+kind+"-volume", pa)
	if err != nil {
		return
	}
	for _, f := range strings.Fields(v) {
		if strings.HasSuffix(f, "%") {
			vol, _ = strconv.Atoi(strings.TrimSuffix(f, "%"))
			break
		}
	}
	m, _ := out("pactl", "get-"+kind+"-mute", pa)
	return vol, strings.HasSuffix(m, "yes"), true
}

func audioState() Audio {
	var a Audio
	a.Volume, a.Muted, a.OK = readAudio(false)
	_, a.MicMuted, a.MicOK = readAudio(true)
	return a
}

func setVolume(pct int) error {
	wp, pa, _ := target(false)
	if have("wpctl") {
		return exec.Command("wpctl", "set-volume", wp, strconv.Itoa(pct)+"%").Run()
	}
	return exec.Command("pactl", "set-sink-volume", pa, strconv.Itoa(pct)+"%").Run()
}

func toggleMute(mic bool) error {
	wp, pa, kind := target(mic)
	if have("wpctl") {
		return exec.Command("wpctl", "set-mute", wp, "toggle").Run()
	}
	return exec.Command("pactl", "set-"+kind+"-mute", pa, "toggle").Run()
}

// ---- media players (MPRIS) ----
func player() (dbus.BusObject, map[string]dbus.Variant) {
	bus, err := dbus.SessionBus()
	if err != nil {
		return nil, nil
	}
	var names []string
	if bus.BusObject().Call("org.freedesktop.DBus.ListNames", 0).Store(&names) != nil {
		return nil, nil
	}
	var first dbus.BusObject
	var firstProps map[string]dbus.Variant
	for _, n := range names {
		if !strings.HasPrefix(n, "org.mpris.MediaPlayer2.") {
			continue
		}
		o := bus.Object(n, "/org/mpris/MediaPlayer2")
		var p map[string]dbus.Variant
		if o.Call("org.freedesktop.DBus.Properties.GetAll", 0, "org.mpris.MediaPlayer2.Player").Store(&p) != nil {
			continue
		}
		if s, _ := p["PlaybackStatus"].Value().(string); s == "Playing" {
			return o, p
		}
		if first == nil {
			first, firstProps = o, p
		}
	}
	return first, firstProps
}

func mediaState() Media {
	o, p := player()
	if o == nil {
		return Media{}
	}
	m := Media{OK: true}
	s, _ := p["PlaybackStatus"].Value().(string)
	m.Playing = s == "Playing"
	if md, ok := p["Metadata"].Value().(map[string]dbus.Variant); ok {
		m.Title, _ = md["xesam:title"].Value().(string)
		if a, ok := md["xesam:artist"].Value().([]string); ok {
			m.Artist = strings.Join(a, ", ")
		}
		switch l := md["mpris:length"].Value().(type) { // microseconds
		case int64:
			m.Dur = int(l / 1e6)
		case uint64:
			m.Dur = int(l / 1e6)
		}
	}
	if us, ok := p["Position"].Value().(int64); ok && m.Dur > 0 {
		m.Pos = min(m.Dur, int(us/1e6))
	}
	m.Seek, _ = p["CanSeek"].Value().(bool)
	if md, ok := p["Metadata"].Value().(map[string]dbus.Variant); ok {
		u, _ := md["mpris:artUrl"].Value().(string)
		m.Art = loadArt(u)
	}
	return m
}

func mediaSeek(seconds int) error {
	o, p := player()
	if o == nil {
		return errors.New("no media player is running")
	}
	md, _ := p["Metadata"].Value().(map[string]dbus.Variant)
	id, ok := md["mpris:trackid"].Value().(dbus.ObjectPath)
	if can, _ := p["CanSeek"].Value().(bool); !can || !ok {
		return errors.New("this player does not allow moving the position")
	}
	err := o.Call("org.mpris.MediaPlayer2.Player.SetPosition", 0, id, int64(seconds)*1e6).Err
	time.Sleep(200 * time.Millisecond)
	return err
}

func mediaKey(k string) error {
	o, _ := player()
	if o == nil {
		return errors.New("no media player is running")
	}
	method := map[string]string{"playpause": "PlayPause", "next": "Next", "prev": "Previous"}[k]
	err := o.Call("org.mpris.MediaPlayer2.Player."+method, 0).Err
	time.Sleep(200 * time.Millisecond) // let the player update before we report its state
	return err
}

// ---- keys ----
// Linux input event codes, for ydotool.
var evdev = map[string]int{
	"ctrl": 29, "shift": 42, "alt": 56, "win": 125, "super": 125, "enter": 28, "tab": 15, "esc": 1, "space": 57,
	"backspace": 14, "delete": 111, "insert": 110, "home": 102, "end": 107, "pageup": 104, "pagedown": 109,
	"left": 105, "up": 103, "right": 106, "down": 108, "printscreen": 99,
	"a": 30, "b": 48, "c": 46, "d": 32, "e": 18, "f": 33, "g": 34, "h": 35, "i": 23, "j": 36, "k": 37, "l": 38,
	"m": 50, "n": 49, "o": 24, "p": 25, "q": 16, "r": 19, "s": 31, "t": 20, "u": 22, "v": 47, "w": 17, "x": 45,
	"y": 21, "z": 44, "1": 2, "2": 3, "3": 4, "4": 5, "5": 6, "6": 7, "7": 8, "8": 9, "9": 10, "0": 11,
	"f1": 59, "f2": 60, "f3": 61, "f4": 62, "f5": 63, "f6": 64, "f7": 65, "f8": 66, "f9": 67, "f10": 68, "f11": 87, "f12": 88,
}

func sendKeys(combo string) error {
	parts := strings.Split(strings.ToLower(strings.ReplaceAll(combo, " ", "")), "+")
	for _, p := range parts {
		if _, ok := evdev[p]; !ok {
			return errors.New("unknown key " + p)
		}
	}
	if have("ydotool") {
		var a []string
		for _, p := range parts {
			a = append(a, strconv.Itoa(evdev[p])+":1")
		}
		for i := len(parts) - 1; i >= 0; i-- {
			a = append(a, strconv.Itoa(evdev[parts[i]])+":0")
		}
		if exec.Command("ydotool", append([]string{"key"}, a...)...).Run() != nil {
			return errors.New("ydotool failed - is its service (ydotoold) running?")
		}
		return nil
	}
	mods := map[string]string{"ctrl": "ctrl", "shift": "shift", "alt": "alt", "win": "logo", "super": "logo"}
	names := map[string]string{"enter": "Return", "tab": "Tab", "esc": "Escape", "space": "space", "backspace": "BackSpace", "delete": "Delete", "insert": "Insert", "home": "Home", "end": "End", "pageup": "Prior", "pagedown": "Next", "left": "Left", "up": "Up", "right": "Right", "down": "Down", "printscreen": "Print"}
	key := func(p string) string {
		if n, ok := names[p]; ok {
			return n
		}
		if len(p) > 1 && p[0] == 'f' {
			return "F" + p[1:]
		}
		return p
	}
	if os.Getenv("WAYLAND_DISPLAY") != "" && have("wtype") {
		var a []string
		for _, p := range parts {
			if m, ok := mods[p]; ok {
				a = append(a, "-M", m)
			} else {
				a = append(a, "-k", key(p))
			}
		}
		return exec.Command("wtype", a...).Run()
	}
	if os.Getenv("WAYLAND_DISPLAY") == "" && have("xdotool") {
		for i, p := range parts {
			if p == "win" {
				parts[i] = "super"
			} else if _, mod := mods[p]; !mod {
				parts[i] = key(p)
			}
		}
		return exec.Command("xdotool", "key", strings.Join(parts, "+")).Run()
	}
	return errors.New("install ydotool to send key combinations")
}

// ---- launching ----
// The agent runs at nice 19 and an unprivileged process cannot undo that for its children,
// so programs are started by the user's systemd instead.
func launch(target string, args []string) error {
	if target == "" {
		return errors.New("no program set in deck.json")
	}
	path, err := exec.LookPath(target)
	if err != nil {
		return errors.New(target + " was not found on this PC")
	}
	if have("systemd-run") {
		a := append([]string{"--user", "--collect", "--quiet", "--property=KillMode=process", "--", path}, args...)
		if exec.Command("systemd-run", a...).Run() == nil {
			return nil
		}
	}
	c := exec.Command(path, args...)
	if err := c.Start(); err != nil {
		return err
	}
	go c.Wait()
	return nil
}

func openURL(u string) error { return launch("xdg-open", []string{u}) }

func linuxTerminal() string {
	for _, t := range []string{os.Getenv("TERMINAL"), "konsole", "gnome-terminal", "kitty", "alacritty", "foot", "xfce4-terminal", "xterm"} {
		if t != "" && have(t) {
			return t
		}
	}
	return "xterm"
}

func lockPC() error {
	if exec.Command("loginctl", "lock-session").Run() == nil {
		return nil
	}
	return exec.Command("xdg-screensaver", "lock").Run()
}

func sleepPC() error {
	go func() {
		time.Sleep(700 * time.Millisecond)
		_ = exec.Command("systemctl", "suspend").Run()
	}()
	return nil
}
