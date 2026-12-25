package main

import (
	"log"
	"path/filepath"
	"runtime"
	"strings"
	"sync"
)

// Cool is one row of the phone's Cooling card: a temperature with the fan that cools it.
// C < 0: no temperature; RPM < 0: no (trustworthy) fan reading. State: "" or "sleeping" (GPU powered down).
type Cool struct {
	Name  string  `json:"name"`
	C     float64 `json:"c"`
	RPM   int     `json:"rpm"`
	State string  `json:"state,omitempty"`
}

var (
	fansBrokenMu sync.Mutex
	fansBroken   bool // sticky: once the fans were seen reading 0 RPM on a hot CPU, their readings are not trusted
)

// buildCooling picks CPU, GPU and board temperatures from s.Temps, pairs each with its fan from s.Fans,
// and drops fan readings that are clearly wrong (all 0 RPM while the CPU is at 65 °C or more: some laptop
// drivers, e.g. bitland_mifs on Xiaomi/Redmi, report 0 for spinning fans).
func buildCooling(s *Status) {
	cpu, gpu, board := -1.0, -1.0, -1.0
	cpuExact := false
	for _, t := range s.Temps {
		n := strings.ToLower(t.Name)
		switch {
		case n == "cpu" || n == "cpu package" || strings.Contains(n, "package") || strings.Contains(n, "tctl") || strings.Contains(n, "tdie"):
			if !cpuExact || t.C > cpu {
				cpu, cpuExact = t.C, true
			}
		case strings.HasPrefix(n, "cpu") || strings.Contains(n, "core"):
			if !cpuExact && t.C > cpu {
				cpu = t.C
			}
		case strings.Contains(n, "gpu") || strings.Contains(n, "geforce") || strings.Contains(n, "radeon") || strings.Contains(n, "quadro"):
			if t.C > gpu {
				gpu = t.C
			}
		case strings.Contains(n, "acpi") || strings.Contains(n, "board") || strings.Contains(n, "system") || strings.Contains(n, "chassis"):
			if t.C > board {
				board = t.C
			}
		}
	}

	fansBrokenMu.Lock()
	if cfg.FansBroken {
		fansBroken = true // remembered from an earlier run
	}
	if !fansBroken && len(s.Fans) > 0 && cpu >= 65 {
		all0 := true
		for _, f := range s.Fans {
			if f.RPM > 0 {
				all0 = false
			}
		}
		if all0 {
			fansBroken = true
			cfg.FansBroken = true
			saveConfig() // remembered across restarts: at idle temperatures a broken driver is indistinguishable from resting fans
			log.Printf("fan readings ignored: every fan reads 0 RPM with the CPU at %.0f °C (driver does not report real speeds)", cpu)
		}
	}
	broken := fansBroken
	fansBrokenMu.Unlock()
	if broken {
		s.Fans = []Fan{}
	}

	cpuFan, gpuFan, sysFan := -1, -1, -1
	var spare []int
	for _, f := range s.Fans {
		n := strings.ToLower(f.Name)
		switch {
		case strings.Contains(n, "cpu") && cpuFan < 0:
			cpuFan = f.RPM
		case (strings.Contains(n, "gpu") || strings.Contains(n, "vga")) && gpuFan < 0:
			gpuFan = f.RPM
		case (strings.Contains(n, "sys") || strings.Contains(n, "chassis") || strings.Contains(n, "case")) && sysFan < 0:
			sysFan = f.RPM
		default:
			spare = append(spare, f.RPM)
		}
	}
	for _, r := range spare { // unnamed fans ("Fan 1"): CPU first, then the board
		if cpuFan < 0 {
			cpuFan = r
		} else if sysFan < 0 {
			sysFan = r
		}
	}

	state := ""
	if gpu < 0 {
		switch dGPUState() {
		case "sleeping":
			state = "sleeping"
		case "on":
			state = "no data" // present but unreadable (e.g. nvidia-smi broken until the PC is rebooted after a driver update)
		}
	}
	s.Cooling = []Cool{}
	if cpu >= 0 || cpuFan >= 0 {
		s.Cooling = append(s.Cooling, Cool{"CPU", cpu, cpuFan, ""})
	}
	if gpu >= 0 || gpuFan >= 0 || state != "" {
		s.Cooling = append(s.Cooling, Cool{"GPU", gpu, gpuFan, state})
	}
	if board >= 0 || sysFan >= 0 {
		s.Cooling = append(s.Cooling, Cool{"Board", board, sysFan, ""})
	}
}

// dGPUState: "" (no NVIDIA GPU / not Linux), "sleeping" or "on". Linux laptops power the discrete NVIDIA GPU
// down when unused (runtime PM); asking nvidia-smi for its temperature would wake it up and drain the battery,
// so the agent leaves it alone while it sleeps.
func dGPUState() string {
	if runtime.GOOS != "linux" {
		return ""
	}
	devs, _ := filepath.Glob("/sys/bus/pci/devices/*")
	for _, d := range devs {
		if rd(filepath.Join(d, "vendor")) != "0x10de" || !strings.HasPrefix(rd(filepath.Join(d, "class")), "0x03") {
			continue
		}
		if st := rd(filepath.Join(d, "power", "runtime_status")); st == "suspended" || st == "suspending" {
			return "sleeping"
		}
		return "on"
	}
	return ""
}

func dGPUSleeping() bool { return dGPUState() == "sleeping" }
