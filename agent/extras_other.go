//go:build !windows

package main

import (
	"encoding/json"
	"os"
	"os/exec"
	"strconv"
	"strings"
	"sync"
	"time"

	"github.com/godbus/dbus/v5"
)

// ---- volume per program (PulseAudio / PipeWire through pactl) ----
type sinkInput struct {
	Index  int  `json:"index"`
	Mute   bool `json:"mute"`
	Corked bool `json:"corked"`
	Volume map[string]struct {
		Percent string `json:"value_percent"`
	} `json:"volume"`
	Props map[string]string `json:"properties"`
}

func sinkInputs() []sinkInput {
	var l []sinkInput
	if !have("pactl") {
		return l
	}
	b, err := exec.Command("pactl", "-f", "json", "list", "sink-inputs").Output()
	if err == nil {
		_ = json.Unmarshal(b, &l)
	}
	return l
}

func appKey(s sinkInput) (string, string) {
	n := s.Props["application.name"]
	if n == "" {
		n = s.Props["media.name"]
	}
	return strings.ToLower(n), n
}

func appVolumes() []AppVol {
	out := []AppVol{}
	at := map[string]bool{}
	for _, s := range sinkInputs() {
		key, name := appKey(s)
		if key == "" || at[key] {
			continue
		}
		at[key] = true
		pct := 0
		for _, c := range s.Volume {
			pct, _ = strconv.Atoi(strings.TrimSuffix(c.Percent, "%"))
			break
		}
		out = append(out, AppVol{Key: key, Name: name, Volume: pct, Muted: s.Mute, Active: !s.Corked})
	}
	return out
}

func forApp(key string, args func(idx string) []string) error {
	for _, s := range sinkInputs() {
		if k, _ := appKey(s); k == key {
			if err := exec.Command("pactl", args(strconv.Itoa(s.Index))...).Run(); err != nil {
				return err
			}
		}
	}
	return nil
}

func setAppVolume(key string, pct int) error {
	return forApp(key, func(i string) []string { return []string{"set-sink-input-volume", i, strconv.Itoa(pct) + "%"} })
}

func toggleAppMute(key string) error {
	return forApp(key, func(i string) []string { return []string{"set-sink-input-mute", i, "toggle"} })
}

// ---- restart / shut down ----
func powerNow(action string) {
	verb := "poweroff"
	if action == "restart" {
		verb = "reboot"
	}
	_ = exec.Command("systemctl", verb).Run()
}

// ---- is the screen locked ----
func pcLocked() bool {
	s := os.Getenv("XDG_SESSION_ID")
	if s == "" || !have("loginctl") {
		return false
	}
	b, err := exec.Command("loginctl", "show-session", s, "-p", "LockedHint", "--value").Output()
	return err == nil && strings.TrimSpace(string(b)) == "yes"
}

// ---- notifications: watch the session bus for Notify calls ----
var noteWatch sync.Once

func refreshNotes() { noteWatch.Do(func() { go watchNotes() }) }

func watchNotes() {
	conn, err := dbus.SessionBusPrivate()
	if err == nil {
		err = conn.Auth(nil)
	}
	if err == nil {
		err = conn.Hello()
	}
	if err == nil {
		rule := []string{"type='method_call',interface='org.freedesktop.Notifications',member='Notify'"}
		err = conn.BusObject().Call("org.freedesktop.DBus.Monitoring.BecomeMonitor", 0, rule, uint32(0)).Err
	}
	if err != nil {
		setNotes(nil, "Could not watch notifications")
		return
	}
	msgs := make(chan *dbus.Message, 32)
	conn.Eavesdrop(msgs)
	var id uint32
	var list []Note
	for m := range msgs {
		// app_name, replaces_id, app_icon, summary, body, actions, hints, timeout
		if m.Type != dbus.TypeMethodCall || len(m.Body) < 5 {
			continue
		}
		app, _ := m.Body[0].(string)
		title, _ := m.Body[3].(string)
		body, _ := m.Body[4].(string)
		id++
		list = append([]Note{{ID: id, App: app, Title: title, Body: body, At: time.Now().Unix()}}, list...)
		if len(list) > maxNotes {
			list = list[:maxNotes]
		}
		if notesOn() {
			setNotes(append([]Note{}, list...), "")
		} else {
			list = nil // switched off: keep nothing
		}
	}
}
