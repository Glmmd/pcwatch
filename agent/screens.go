package main

// Screen brightness, one entry per monitor. Only read when the phone asks (the widget is on screen),
// because talking to a monitor is slow.

import (
	"errors"
	"sync"
	"time"
)

type Screen struct {
	ID    string `json:"id"`
	Name  string `json:"name"`
	Level int    `json:"level"` // percent
}

var (
	screenMu    sync.Mutex // monitors answer one command at a time
	screenCache []Screen
	screenTime  time.Time
)

func screenList() []Screen {
	screenMu.Lock()
	defer screenMu.Unlock()
	if time.Since(screenTime) > 3*time.Second {
		screenCache = readScreens()
		screenTime = time.Now()
	}
	return append([]Screen{}, screenCache...)
}

func setScreen(id string, pct int) error {
	screenMu.Lock()
	defer screenMu.Unlock()
	for i := range screenCache {
		if screenCache[i].ID != id {
			continue
		}
		if err := writeScreen(id, pct); err != nil {
			return err
		}
		screenCache[i].Level = pct
		screenTime = time.Now() // some monitors report the old value for a moment
		return nil
	}
	return errors.New("that screen is not connected")
}
