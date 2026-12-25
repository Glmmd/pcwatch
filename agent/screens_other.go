//go:build !windows

package main

// Laptop panels are set through the kernel backlight (logind lets the logged-in user do that without
// root), external monitors through ddcutil when it is installed.

import (
	"context"
	"errors"
	"math"
	"os"
	"os/exec"
	"path/filepath"
	"strconv"
	"strings"
	"time"
)

type ddcMonitor struct{ bus, name string }

var (
	ddcFound []ddcMonitor
	ddcTime  time.Time
)

// backlight picks the one kernel backlight to use: firmware, then platform, then raw.
func backlight() string {
	dirs, _ := filepath.Glob("/sys/class/backlight/*")
	for _, want := range []string{"firmware", "platform", "raw"} {
		for _, d := range dirs {
			if b, _ := os.ReadFile(d + "/type"); strings.TrimSpace(string(b)) == want {
				return d
			}
		}
	}
	return ""
}

func sysInt(path string) int {
	b, _ := os.ReadFile(path)
	n, _ := strconv.Atoi(strings.TrimSpace(string(b)))
	return n
}

func ddcutil(args ...string) (string, error) {
	ctx, cancel := context.WithTimeout(context.Background(), 4*time.Second)
	defer cancel()
	b, err := exec.CommandContext(ctx, "ddcutil", args...).Output()
	return string(b), err
}

// ddcMonitors lists external monitors; looking for them takes seconds, so the answer is kept a minute.
func ddcMonitors() []ddcMonitor {
	if !have("ddcutil") || time.Since(ddcTime) < time.Minute {
		return ddcFound
	}
	ddcTime = time.Now()
	out, err := ddcutil("detect", "--brief")
	if err != nil {
		return ddcFound
	}
	ddcFound = nil
	usable, bus := false, ""
	for _, l := range strings.Split(out, "\n") {
		t := strings.TrimSpace(l)
		switch {
		case !strings.HasPrefix(l, " ") && t != "":
			usable, bus = strings.HasPrefix(t, "Display "), "" // "Invalid display" blocks are skipped
		case usable && strings.HasPrefix(t, "I2C bus:"):
			bus = t[strings.LastIndex(t, "-")+1:]
		case usable && bus != "" && strings.HasPrefix(t, "Monitor:"):
			p := strings.Split(strings.TrimSpace(strings.TrimPrefix(t, "Monitor:")), ":")
			name := p[0]
			if len(p) > 1 && p[1] != "" {
				name = p[1]
			}
			ddcFound = append(ddcFound, ddcMonitor{bus, clean(name, 40)})
		}
	}
	return ddcFound
}

// ddcLevel reads VCP feature 0x10 (brightness): "VCP 10 C <current> <maximum>".
func ddcLevel(bus string) (cur, top int, ok bool) {
	out, err := ddcutil("getvcp", "10", "--brief", "--bus", bus)
	f := strings.Fields(out)
	if err != nil || len(f) < 5 {
		return 0, 0, false
	}
	cur, _ = strconv.Atoi(f[3])
	top, _ = strconv.Atoi(f[4])
	return cur, top, top > 0
}

func percent(cur, top int) int { return int(math.Round(float64(cur) * 100 / float64(top))) }

func readScreens() []Screen {
	out := []Screen{}
	if d := backlight(); d != "" {
		if top := sysInt(d + "/max_brightness"); top > 0 {
			out = append(out, Screen{ID: "backlight", Name: "Laptop screen", Level: percent(sysInt(d+"/brightness"), top)})
		}
	}
	for _, m := range ddcMonitors() {
		if cur, top, ok := ddcLevel(m.bus); ok {
			out = append(out, Screen{ID: "ddc-" + m.bus, Name: m.name, Level: percent(cur, top)})
		}
	}
	return out
}

func writeScreen(id string, pct int) error {
	if id == "backlight" {
		d := backlight()
		if d == "" {
			return errors.New("no laptop screen found")
		}
		v := strconv.Itoa(int(math.Round(float64(sysInt(d+"/max_brightness")) * float64(pct) / 100)))
		if os.WriteFile(d+"/brightness", []byte(v), 0o644) == nil {
			return nil
		}
		return exec.Command("busctl", "call", "org.freedesktop.login1", "/org/freedesktop/login1/session/auto",
			"org.freedesktop.login1.Session", "SetBrightness", "ssu", "backlight", filepath.Base(d), v).Run()
	}
	bus := strings.TrimPrefix(id, "ddc-")
	_, top, ok := ddcLevel(bus)
	if !ok {
		return errors.New("the monitor did not answer")
	}
	_, err := ddcutil("setvcp", "10", strconv.Itoa(int(math.Round(float64(top)*float64(pct)/100))), "--bus", bus)
	return err
}
