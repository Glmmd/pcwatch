//go:build !windows

package main

import (
	"os"
	"os/exec"
	"runtime"
	"strconv"
	"strings"
	"syscall"
)

// Run at the lowest CPU priority so the agent can never slow the PC down.
func lowerPriority() {
	_ = syscall.Setpriority(syscall.PRIO_PROCESS, 0, 19)
}

func battWindows(s *Status) {}

func hideWindow(c *exec.Cmd) {}

func readThermalZones() []Temp { return nil }

// prettyOSName: "CachyOS Linux" from /etc/os-release (gopsutil gives "cachyos" with no version on rolling distros).
func prettyOSName() string {
	b, err := os.ReadFile("/etc/os-release")
	if err != nil {
		return ""
	}
	for _, l := range strings.Split(string(b), "\n") {
		if strings.HasPrefix(l, "PRETTY_NAME=") {
			return strings.Trim(strings.TrimPrefix(l, "PRETTY_NAME="), `"'`)
		}
	}
	return ""
}

// isKernelThread: Linux kernel threads (kworker, ksoftirqd...) have an empty command line. They are not
// programs the user can recognise, so the busiest-programs list skips them.
func isKernelThread(pid int32) bool {
	if runtime.GOOS != "linux" {
		return false
	}
	b, err := os.ReadFile("/proc/" + strconv.Itoa(int(pid)) + "/cmdline")
	return err == nil && len(b) == 0
}
