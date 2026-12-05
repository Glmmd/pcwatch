package main

import (
	"context"
	"encoding/json"
	"net/http"
	"os"
	"os/exec"
	"path/filepath"
	"runtime"
	"strconv"
	"strings"
	"sync"
	"time"
)

// Temperatures and fans.
//   Linux:   /sys/class/hwmon (no extra software).
//   Windows: Windows exposes no fan data itself. If LibreHardwareMonitor (or OpenHardwareMonitor)
//            is running with "Remote Web Server" enabled (port 8085), the agent reads it.
func readSensors(s *Status) {
	if runtime.GOOS == "linux" {
		readHwmon(s)
		if len(s.Temps)+len(s.Fans) > 0 {
			s.Sensors = "hwmon"
		}
	}
	usedLHM := false
	if len(s.Temps)+len(s.Fans) == 0 {
		if t, f, ok := readLHM(); ok {
			s.Temps, s.Fans, s.Sensors = t, f, "LibreHardwareMonitor"
			usedLHM = true
		}
	}
	if !usedLHM {
		// whatever needs no extra software: NVIDIA GPU via nvidia-smi, Windows ACPI thermal zones
		src := []string{}
		if s.Sensors != "" {
			src = append(src, s.Sensors)
		}
		if t, f, ok := readNvidia(); ok {
			s.Temps = append(s.Temps, t...)
			s.Fans = append(s.Fans, f...)
			src = append(src, "nvidia-smi")
		}
		if z := readThermalZones(); len(z) > 0 {
			s.Temps = append(s.Temps, z...)
			src = append(src, "ACPI")
		}
		if len(src) > 0 {
			s.Sensors = strings.Join(src, "+")
		}
	}
	if s.Sensors == "" {
		s.Sensors = "none"
	}
}

// ---- NVIDIA GPU (nvidia-smi ships with the driver; no admin needed) ----
var (
	nvMu    sync.Mutex
	nvAt    time.Time
	nvRetry time.Time
	nvT     []Temp
	nvF     []Fan
	nvOK    bool
)

func readNvidia() ([]Temp, []Fan, bool) {
	nvMu.Lock()
	defer nvMu.Unlock()
	if time.Since(nvAt) < 3*time.Second {
		return nvT, nvF, nvOK
	}
	if time.Now().Before(nvRetry) {
		return nil, nil, false
	}
	path, err := exec.LookPath("nvidia-smi")
	if err != nil {
		nvRetry = time.Now().Add(10 * time.Minute) // not installed: stop looking for a while
		return nil, nil, false
	}
	ctx, cancel := context.WithTimeout(context.Background(), 3*time.Second)
	defer cancel()
	cmd := exec.CommandContext(ctx, path, "--query-gpu=name,temperature.gpu,fan.speed", "--format=csv,noheader,nounits")
	hideWindow(cmd)
	out, err := cmd.Output()
	if err != nil {
		nvRetry = time.Now().Add(60 * time.Second)
		return nil, nil, false
	}
	nvT, nvF, nvOK = nil, nil, false
	for _, line := range strings.Split(strings.TrimSpace(string(out)), "\n") {
		f := strings.Split(line, ",")
		if len(f) < 3 {
			continue
		}
		name := strings.TrimSpace(strings.TrimPrefix(strings.TrimSpace(f[0]), "NVIDIA "))
		if t, err := strconv.ParseFloat(strings.TrimSpace(f[1]), 64); err == nil {
			nvT = append(nvT, Temp{name, t})
			nvOK = true
		}
		// fan.speed is only a percentage (and "[N/A]" on most laptops), and many GPUs stop their
		// fans at idle, so it is deliberately not reported as an RPM fan (it would trigger "fan stopped").
	}
	nvAt = time.Now()
	return nvT, nvF, nvOK
}

func readHwmon(s *Status) {
	dirs, _ := filepath.Glob("/sys/class/hwmon/hwmon*")
	for _, d := range dirs {
		name := rd(filepath.Join(d, "name"))
		temps, _ := filepath.Glob(filepath.Join(d, "temp*_input"))
		for _, t := range temps {
			v, err := strconv.Atoi(rd(t))
			if err != nil || v <= 0 || v > 150000 {
				continue
			}
			label := rd(strings.TrimSuffix(t, "_input") + "_label")
			if label == "" {
				label = strings.TrimSuffix(filepath.Base(t), "_input")
			}
			s.Temps = append(s.Temps, Temp{name + " " + label, float64(v) / 1000})
		}
		fans, _ := filepath.Glob(filepath.Join(d, "fan*_input"))
		for _, f := range fans {
			if v, err := strconv.Atoi(rd(f)); err == nil {
				s.Fans = append(s.Fans, Fan{name + " " + strings.TrimSuffix(filepath.Base(f), "_input"), v})
			}
		}
	}
}

func rd(p string) string {
	b, err := os.ReadFile(p)
	if err != nil {
		return ""
	}
	return strings.TrimSpace(string(b))
}

// ---- LibreHardwareMonitor remote web server ----
type lhmNode struct {
	Text     string    `json:"Text"`
	Value    string    `json:"Value"`
	Children []lhmNode `json:"Children"`
}

var (
	lhmMu    sync.Mutex
	lhmRetry time.Time
	lhmC     = &http.Client{Timeout: 700 * time.Millisecond}
)

func readLHM() ([]Temp, []Fan, bool) {
	lhmMu.Lock()
	defer lhmMu.Unlock()
	if time.Now().Before(lhmRetry) {
		return nil, nil, false
	}
	resp, err := lhmC.Get("http://127.0.0.1:8085/data.json")
	if err != nil {
		lhmRetry = time.Now().Add(30 * time.Second) // back off while it isn't running
		return nil, nil, false
	}
	defer resp.Body.Close()
	var root lhmNode
	if json.NewDecoder(resp.Body).Decode(&root) != nil {
		lhmRetry = time.Now().Add(30 * time.Second)
		return nil, nil, false
	}
	var temps []Temp
	var fans []Fan
	var walk func(n lhmNode, path string)
	walk = func(n lhmNode, path string) {
		p := path
		if n.Text != "" && n.Text != "Sensor" {
			if p != "" {
				p += " / "
			}
			p += n.Text
		}
		if len(n.Children) == 0 {
			v := strings.TrimSpace(n.Value)
			switch {
			case strings.HasSuffix(v, "RPM"):
				num := strings.TrimSpace(strings.TrimSuffix(v, "RPM"))
				num = strings.ReplaceAll(num, ",", "")
				if f, err := strconv.ParseFloat(num, 64); err == nil {
					fans = append(fans, Fan{n.Text, int(f)})
				}
			case strings.HasSuffix(v, "°C"), strings.HasSuffix(v, "C") && strings.Contains(v, "°"):
				num := strings.TrimSpace(v[:strings.Index(v, " ")])
				num = strings.Replace(num, ",", ".", 1)
				if f, err := strconv.ParseFloat(num, 64); err == nil {
					temps = append(temps, Temp{shortPath(p), f})
				}
			}
			return
		}
		for _, c := range n.Children {
			walk(c, p)
		}
	}
	walk(root, "")
	return temps, fans, true
}

// keep names short for a phone screen: "<hardware> / Temperatures / CPU Package" -> "<hardware> CPU Package"
func shortPath(p string) string {
	parts := strings.Split(p, " / ")
	if len(parts) >= 3 {
		return parts[len(parts)-3] + " " + parts[len(parts)-1]
	}
	return p
}

func readBattery(s *Status) {
	if runtime.GOOS == "windows" {
		battWindows(s)
		return
	}
	bs, _ := filepath.Glob("/sys/class/power_supply/BAT*")
	if len(bs) == 0 {
		return
	}
	if v, err := strconv.Atoi(rd(filepath.Join(bs[0], "capacity"))); err == nil {
		s.Battery = v
		st := rd(filepath.Join(bs[0], "status"))
		s.Charging = st == "Charging" || st == "Full"
	}
}
