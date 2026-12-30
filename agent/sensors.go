package main

import (
	"context"
	"encoding/json"
	"net/http"
	"os"
	"os/exec"
	"path/filepath"
	"regexp"
	"runtime"
	"sort"
	"strconv"
	"strings"
	"sync"
	"time"
)

// Temperatures and fans.
//
//	Linux:   /sys/class/hwmon (no extra software).
//	Windows: Windows exposes no fan data itself. If LibreHardwareMonitor (or OpenHardwareMonitor)
//	         is running with "Remote Web Server" enabled (port 8085), the agent reads it.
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
		if dGPUSleeping() {
			// leave a powered-down laptop GPU asleep (nvidia-smi would wake it)
		} else if t, f, ok := timedNvidia(); ok {
			s.Temps = append(s.Temps, t...)
			s.Fans = append(s.Fans, f...)
			src = append(src, "nvidia-smi")
		}
		var z []Temp
		step("temperature zones", func() { z = readThermalZones() })
		if len(z) > 0 {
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
	s.Temps = tidyTemps(s.Temps)
	buildCooling(s)
}

// ---- NVIDIA GPU (nvidia-smi ships with the driver; no admin needed) ----
var (
	nvMu    sync.Mutex
	nvAt    time.Time
	nvGood  time.Time
	nvRetry time.Time
	nvT     []Temp
	nvF     []Fan
	nvOK    bool
)

// nvidia-smi is not always on PATH for a background process; try the usual install locations too.
func findNvidiaSmi() string {
	if p, err := exec.LookPath("nvidia-smi"); err == nil {
		return p
	}
	for _, p := range []string{
		filepath.Join(os.Getenv("SystemRoot"), "System32", "nvidia-smi.exe"),
		filepath.Join(os.Getenv("ProgramFiles"), "NVIDIA Corporation", "NVSMI", "nvidia-smi.exe"),
	} {
		if _, err := os.Stat(p); err == nil {
			return p
		}
	}
	return ""
}

// nvidia-smi is occasionally slow or fails (GPU waking from idle, driver busy). Keep showing the last good
// reading for a while instead of making the GPU temperature vanish for a minute.
const nvStale = 2 * time.Minute

func readNvidia() ([]Temp, []Fan, bool) {
	nvMu.Lock()
	defer nvMu.Unlock()
	if time.Since(nvAt) < 3*time.Second {
		return nvT, nvF, nvOK
	}
	fail := func(retry time.Duration) ([]Temp, []Fan, bool) {
		nvRetry = time.Now().Add(retry)
		if nvOK && time.Since(nvGood) < nvStale {
			return nvT, nvF, true
		}
		nvT, nvF, nvOK = nil, nil, false
		return nil, nil, false
	}
	if time.Now().Before(nvRetry) {
		if nvOK && time.Since(nvGood) < nvStale {
			return nvT, nvF, true
		}
		return nil, nil, false
	}
	path := findNvidiaSmi()
	if path == "" {
		nvRetry = time.Now().Add(10 * time.Minute) // not installed: stop looking for a while
		return nil, nil, false
	}
	ctx, cancel := context.WithTimeout(context.Background(), 6*time.Second)
	defer cancel()
	cmd := exec.CommandContext(ctx, path, "--query-gpu=name,temperature.gpu,fan.speed", "--format=csv,noheader,nounits")
	hideWindow(cmd)
	out, err := cmd.Output()
	if err != nil {
		return fail(10 * time.Second)
	}
	var t []Temp
	for _, line := range strings.Split(strings.TrimSpace(string(out)), "\n") {
		f := strings.Split(line, ",")
		if len(f) < 2 {
			continue
		}
		name := strings.TrimSpace(strings.TrimPrefix(strings.TrimSpace(f[0]), "NVIDIA "))
		if v, err := strconv.ParseFloat(strings.TrimSpace(f[1]), 64); err == nil {
			t = append(t, Temp{name, v})
		}
		// fan.speed is only a percentage (and "[N/A]" on most laptops), and many GPUs stop their
		// fans at idle, so it is deliberately not reported as an RPM fan (it would trigger "fan stopped").
	}
	if len(t) == 0 {
		return fail(10 * time.Second)
	}
	nvT, nvF, nvOK = t, nil, true
	nvAt, nvGood = time.Now(), time.Now()
	return nvT, nvF, nvOK
}

func readHwmon(s *Status) {
	dirs, _ := filepath.Glob("/sys/class/hwmon/hwmon*")
	sort.Strings(dirs)
	fanN := 0
	for _, d := range dirs {
		chip := rd(filepath.Join(d, "name"))
		temps, _ := filepath.Glob(filepath.Join(d, "temp*_input"))
		sort.Strings(temps)
		for _, t := range temps {
			v, err := strconv.Atoi(rd(t))
			if err != nil || v <= 0 || v > 150000 {
				continue
			}
			label := rd(strings.TrimSuffix(t, "_input") + "_label")
			if name, ok := hwmonTempName(chip, label); ok {
				s.Temps = append(s.Temps, Temp{name, float64(v) / 1000})
			}
		}
		fans, _ := filepath.Glob(filepath.Join(d, "fan*_input"))
		sort.Strings(fans)
		for _, f := range fans {
			if v, err := strconv.Atoi(rd(f)); err == nil {
				fanN++
				label := rd(strings.TrimSuffix(f, "_input") + "_label")
				if label == "" {
					label = "Fan " + strconv.Itoa(fanN)
				}
				s.Fans = append(s.Fans, Fan{label, v})
			}
		}
	}
}

// hwmonTempName turns a hwmon chip + label into a short name for the phone. ok=false: skip this sensor.
func hwmonTempName(chip, label string) (string, bool) {
	l := strings.ToLower(label)
	switch {
	case chip == "coretemp":
		if strings.HasPrefix(l, "package") {
			return "CPU package", true
		}
		return "CPU " + label, true // "CPU Core 12": folded into one row by tidyTemps
	case chip == "k10temp" || chip == "zenpower":
		switch {
		case l == "tctl" || l == "tdie" || label == "":
			return "CPU", true
		case strings.HasPrefix(l, "tccd"):
			return "CPU CCD" + strings.TrimPrefix(l, "tccd"), true
		}
		return "CPU " + label, true
	case chip == "nvme":
		if l == "composite" || label == "" {
			return "NVMe SSD", true
		}
		return "", false // per-die sensors of the same drive: noise on a phone
	case chip == "spd5118" || chip == "jc42" || chip == "ee1004":
		return "RAM", true
	case strings.HasPrefix(chip, "iwlwifi") || strings.HasPrefix(chip, "ath") || strings.HasPrefix(chip, "mt7") || strings.HasPrefix(chip, "rtw"):
		return "Wi-Fi", true
	case strings.HasPrefix(chip, "r8169") || strings.HasPrefix(chip, "igc") || strings.HasPrefix(chip, "e1000") || strings.HasPrefix(chip, "atlantic") || strings.HasPrefix(chip, "mlx"):
		return "Ethernet", true
	case chip == "acpitz":
		return "Board (ACPI)", true
	case chip == "amdgpu" || chip == "nouveau" || chip == "radeon" || chip == "i915" || chip == "xe":
		if label == "" || l == "edge" || l == "gpu" {
			return "GPU", true
		}
		return "GPU " + label, true
	case chip == "drivetemp":
		return "Drive", true
	}
	if label == "" {
		return chip, true
	}
	return chip + " " + label, true
}

var perCore = regexp.MustCompile(`(?i)\bcore\s*#?\d+$`)

// tidyTemps keeps the list short enough for a phone: every per-core reading becomes one
// "CPU cores (hottest)" row (in place of the first core), "Distance to TjMax" values (not temperatures
// of anything) are dropped, and repeated names are numbered ("RAM", "RAM 2").
func tidyTemps(in []Temp) []Temp {
	out := make([]Temp, 0, len(in))
	coreAt, seen := -1, map[string]int{}
	for _, t := range in {
		if strings.Contains(strings.ToLower(t.Name), "distance to tjmax") {
			continue
		}
		if perCore.MatchString(t.Name) {
			if coreAt < 0 {
				coreAt = len(out)
				out = append(out, Temp{"CPU cores (hottest)", t.C})
			} else if t.C > out[coreAt].C {
				out[coreAt].C = t.C
			}
			continue
		}
		seen[t.Name]++
		if n := seen[t.Name]; n > 1 {
			t.Name += " " + strconv.Itoa(n)
		}
		out = append(out, t)
	}
	// most useful first: CPU, then GPU, then everything else in reading order
	rank := func(n string) int {
		switch {
		case strings.HasPrefix(n, "CPU"):
			return 0
		case strings.HasPrefix(n, "GPU"):
			return 1
		}
		return 2
	}
	sort.SliceStable(out, func(i, j int) bool { return rank(out[i].Name) < rank(out[j].Name) })
	return out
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
		// "Not charging" is what a plugged-in laptop at its charge limit reports: count the charger, not just the status
		s.Charging = st == "Charging" || st == "Full" || acOnline()
	}
}

// acOnline: a mains power supply (charger / USB-C PD) is plugged in.
func acOnline() bool {
	ps, _ := filepath.Glob("/sys/class/power_supply/*")
	for _, p := range ps {
		if t := rd(filepath.Join(p, "type")); (t == "Mains" || t == "USB") && rd(filepath.Join(p, "online")) == "1" {
			return true
		}
	}
	return false
}
