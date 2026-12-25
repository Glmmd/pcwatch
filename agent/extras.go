package main

// Notifications, the volume mixer, ending a program and restart / shut down.
// Everything here is only reachable through the encrypted channel.

import (
	"errors"
	"os"
	"sort"
	"strings"
	"sync"
	"time"

	"github.com/shirou/gopsutil/v4/process"
)

// ---- notifications (off unless the user switches them on at the PC) ----

type Note struct {
	ID    uint32 `json:"id"`
	App   string `json:"app"`
	Title string `json:"title"`
	Body  string `json:"body"`
	At    int64  `json:"at"` // unix seconds
}

const maxNotes = 20

var (
	noteMu   sync.Mutex
	notes    []Note // newest first
	noteSeq  uint64 // bumps whenever the list changes
	noteErr  string
	noteSeen = map[uint32]bool{}
)

func setNotes(list []Note, problem string) {
	sort.SliceStable(list, func(a, b int) bool { return list[a].At > list[b].At })
	if len(list) > maxNotes {
		list = list[:maxNotes]
	}
	for i := range list {
		list[i].App = clean(list[i].App, 60)
		list[i].Title = clean(list[i].Title, 120)
		list[i].Body = clean(list[i].Body, 300)
	}
	noteMu.Lock()
	defer noteMu.Unlock()
	changed := len(list) != len(notes) || problem != noteErr
	for i := 0; !changed && i < len(list); i++ {
		changed = list[i] != notes[i]
	}
	if changed {
		notes, noteErr = list, problem
		noteSeq++
	}
}

func notesOn() bool {
	cfgSwitchesRead()
	return cfg.Notifications
}

func setNotifications(on bool) {
	cfg.Approvals = approvalsOn()
	cfg.Notifications = on
	writeConfig()
}

// noteStatus goes into every state reply; the list itself is only sent when the phone asks.
func noteStatus() map[string]any {
	on := notesOn()
	if on {
		refreshNotes()
	}
	noteMu.Lock()
	defer noteMu.Unlock()
	return map[string]any{"on": on, "seq": noteSeq, "error": noteErr}
}

func noteList() []Note {
	if !notesOn() {
		return []Note{}
	}
	noteMu.Lock()
	defer noteMu.Unlock()
	return append([]Note{}, notes...)
}

// ---- volume per program ----

type AppVol struct {
	Key    string `json:"key"`
	Name   string `json:"name"`
	Volume int    `json:"volume"`
	Muted  bool   `json:"muted"`
	Active bool   `json:"active"` // making sound now or recently
}

// ---- ending a program ----

var protected = map[string]bool{
	// Windows: ending these logs you out, blue-screens or leaves no desktop
	"system": true, "registry": true, "memory compression": true, "smss": true, "csrss": true, "wininit": true,
	"services": true, "lsass": true, "winlogon": true, "svchost": true, "dwm": true, "fontdrvhost": true, "explorer": true,
	// Linux
	"systemd": true, "init": true, "xorg": true, "xwayland": true, "kwin_wayland": true, "kwin_x11": true,
	"plasmashell": true, "gnome-shell": true, "dbus-daemon": true, "dbus-broker": true, "sddm": true, "gdm": true,
}

// killProcess ends one process. The name must still match the id, so a reused id cannot hit something else.
func killProcess(pid int, name string) error {
	if pid <= 4 || pid == os.Getpid() {
		return errors.New("that one cannot be ended from the phone")
	}
	p, err := process.NewProcess(int32(pid))
	if err != nil {
		return errors.New("it has already closed")
	}
	n, err := p.Name()
	if err != nil || n != name {
		return errors.New("it has already closed")
	}
	base := strings.TrimSuffix(strings.ToLower(n), ".exe")
	if protected[base] || strings.HasPrefix(base, "pcwatch-agent") {
		return errors.New(n + " is part of the system and cannot be ended from the phone")
	}
	if err := p.Kill(); err != nil {
		return errors.New("the PC refused (it may run as administrator)")
	}
	return nil
}

// ---- restart / shut down ----

func power(action string) error {
	if action != "restart" && action != "shutdown" {
		return errors.New("unknown power action")
	}
	go func() {
		time.Sleep(700 * time.Millisecond) // let the phone get its answer first
		powerNow(action)
	}()
	return nil
}
