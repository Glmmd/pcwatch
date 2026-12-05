//go:build !windows

package main

import (
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"syscall"
)

// Run at the lowest CPU priority so the agent can never slow the PC down.
func lowerPriority() {
	_ = syscall.Setpriority(syscall.PRIO_PROCESS, 0, 19)
}

func battWindows(s *Status) {}

func hideWindow(c *exec.Cmd) {}

func reportFatal(msg string) { fmt.Fprintln(os.Stderr, msg) }

// no tray on Linux: the agent simply keeps running (use -install for a systemd user service)
func runUI() { select {} }

func readThermalZones() []Temp { return nil }

func unitPath() string {
	d, _ := os.UserConfigDir()
	return filepath.Join(d, "systemd", "user", "pcwatch-agent.service")
}

func doInstall() {
	exe, _ := os.Executable()
	unit := "[Unit]\nDescription=pcwatch agent\n\n[Service]\nExecStart=" + exe +
		"\nNice=19\nCPUSchedulingPolicy=idle\nMemoryMax=64M\nRestart=on-failure\n\n[Install]\nWantedBy=default.target\n"
	_ = os.MkdirAll(filepath.Dir(unitPath()), 0o755)
	if err := os.WriteFile(unitPath(), []byte(unit), 0o644); err != nil {
		fmt.Println("install failed:", err)
		return
	}
	_ = exec.Command("systemctl", "--user", "daemon-reload").Run()
	out, err := exec.Command("systemctl", "--user", "enable", "--now", "pcwatch-agent").CombinedOutput()
	fmt.Println(string(out))
	if err != nil {
		fmt.Println("enable failed:", err)
		return
	}
	fmt.Println("Installed: starts at every login. If a firewall is active, allow TCP port 8765 from your LAN only.")
}

func doUninstall() {
	_ = exec.Command("systemctl", "--user", "disable", "--now", "pcwatch-agent").Run()
	_ = os.Remove(unitPath())
	fmt.Println("removed")
}
