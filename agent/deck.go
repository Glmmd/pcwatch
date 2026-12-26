package main

// The control deck: shortcuts defined on the PC (deck.json). The phone only ever sends a shortcut's id;
// programs, addresses and key combinations never come from the network.

import (
	"encoding/json"
	"os"
	"path/filepath"
	"runtime"
	"strings"
	"sync"
	"time"
)

type Shortcut struct {
	ID      string   `json:"id"`
	Label   string   `json:"label"`
	Color   string   `json:"color,omitempty"`
	Type    string   `json:"type"`             // app | url | keys | lock | sleep
	Target  string   `json:"target,omitempty"` // program, address or keys ("ctrl+shift+esc")
	Args    []string `json:"args,omitempty"`
	Confirm bool     `json:"confirm,omitempty"` // ask "are you sure?" on the phone
	Icon    string   `json:"icon,omitempty"`    // phone theme icon name, optional
}

type Audio struct {
	OK       bool `json:"ok"`
	Volume   int  `json:"volume"`
	Muted    bool `json:"muted"`
	MicOK    bool `json:"micOk"`
	MicMuted bool `json:"micMuted"`
}

type Media struct {
	OK      bool   `json:"ok"` // something is loaded in a player
	Title   string `json:"title"`
	Artist  string `json:"artist"`
	Playing bool   `json:"playing"`
	Pos     int    `json:"pos"` // seconds, 0 when the player does not say
	Dur     int    `json:"dur"`
	Seek    bool   `json:"seek"`          // the player lets the position be set
	Art     string `json:"art,omitempty"` // id of the cover or app picture; the picture itself is asked for with "art"
}

type request struct {
	Op    string `json:"op"`
	ID    string `json:"id"`
	Value int    `json:"value"`
	Allow bool   `json:"allow"`
}

var (
	deckMu   sync.Mutex
	deck     []Shortcut
	deckTime time.Time
	deckErr  string
)

func deckPath() string { return filepath.Join(filepath.Dir(cfgPath()), "deck.json") }

func defaultDeck() []Shortcut {
	d := []Shortcut{
		{ID: "browser", Label: "Browser", Color: "#60a5fa", Type: "url", Target: "https://www.google.com"},
		{ID: "terminal", Label: "Terminal", Color: "#94a3b8", Type: "app"},
		{ID: "files", Label: "Files", Color: "#f59e0b", Type: "app"},
		{ID: "editor", Label: "Code editor", Color: "#2dd4bf", Type: "app"},
		{ID: "desktop", Label: "Show desktop", Color: "#a78bfa", Type: "keys", Target: "win+d"},
		{ID: "copy", Label: "Copy", Color: "#84cc16", Type: "keys", Target: "ctrl+c"},
		{ID: "paste", Label: "Paste", Color: "#84cc16", Type: "keys", Target: "ctrl+v"},
		{ID: "lock", Label: "Lock PC", Color: "#f472b6", Type: "lock"},
		{ID: "sleep", Label: "Sleep PC", Color: "#ef4444", Type: "sleep", Confirm: true},
	}
	app := map[string]string{"terminal": "wt.exe", "files": "explorer.exe", "editor": "code"}
	if runtime.GOOS != "windows" {
		app = map[string]string{"terminal": linuxTerminal(), "files": "xdg-open", "editor": "code"}
		d[2].Args = []string{os.Getenv("HOME")}
	}
	for i := range d {
		if d[i].Type == "app" {
			d[i].Target = app[d[i].ID]
		}
	}
	return d
}

// loadDeck re-reads deck.json when it changes, so edits apply without restarting the agent.
func loadDeck() ([]Shortcut, string) {
	deckMu.Lock()
	defer deckMu.Unlock()
	p := deckPath()
	st, err := os.Stat(p)
	if err != nil {
		j, _ := json.MarshalIndent(defaultDeck(), "", "  ")
		_ = os.MkdirAll(filepath.Dir(p), 0o700)
		_ = os.WriteFile(p, j, 0o600)
		if st, err = os.Stat(p); err != nil {
			return defaultDeck(), ""
		}
	}
	if st.ModTime().Equal(deckTime) {
		return deck, deckErr
	}
	deckTime = st.ModTime()
	b, err := os.ReadFile(p)
	var d []Shortcut
	if err == nil {
		err = json.Unmarshal([]byte(strings.TrimPrefix(string(b), "\uFEFF")), &d)
	}
	if err != nil {
		deckErr = "deck.json has a mistake: " + err.Error()
		return deck, deckErr // keep the last good list
	}
	deck, deckErr = d, ""
	return deck, ""
}

func runShortcut(id string) string {
	d, _ := loadDeck()
	for _, s := range d {
		if s.ID != id {
			continue
		}
		var err error
		switch s.Type {
		case "app":
			err = launch(s.Target, s.Args)
		case "url":
			if !strings.HasPrefix(s.Target, "http://") && !strings.HasPrefix(s.Target, "https://") {
				return "Only http(s) addresses can be opened"
			}
			err = openURL(s.Target)
		case "keys":
			err = sendKeys(s.Target)
		case "lock":
			err = lockPC()
		case "sleep":
			err = sleepPC()
		default:
			return "Unknown shortcut type: " + s.Type
		}
		if err != nil {
			return s.Label + ": " + err.Error()
		}
		return ""
	}
	return "No such shortcut"
}

// phoneDeck is the part of each shortcut the phone needs; targets stay on the PC.
func phoneDeck() ([]map[string]any, string) {
	d, e := loadDeck()
	out := make([]map[string]any, 0, len(d))
	for _, s := range d {
		out = append(out, map[string]any{"id": s.ID, "label": s.Label, "color": s.Color, "type": s.Type, "confirm": s.Confirm, "icon": s.Icon})
	}
	return out, e
}

func dispatch(r request) map[string]any {
	phoneSeen()
	var msg string
	var err error
	switch r.Op {
	case "state":
	case "run":
		msg = runShortcut(r.ID)
	case "media":
		if r.ID == "playpause" || r.ID == "next" || r.ID == "prev" {
			err = mediaKey(r.ID)
		}
	case "art":
	case "seek":
		err = mediaSeek(max(0, r.Value))
	case "volume":
		err = setVolume(max(0, min(100, r.Value)))
	case "mute":
		err = toggleMute(false)
	case "micmute":
		err = toggleMute(true)
	case "answer":
		msg = answerPrompt(r.ID, r.Allow)
	case "notes", "mixer", "screens":
	case "bright":
		err = setScreen(r.ID, max(0, min(100, r.Value)))
	case "appvol":
		err = setAppVolume(r.ID, max(0, min(100, r.Value)))
	case "appmute":
		err = toggleAppMute(r.ID)
	case "kill":
		err = killProcess(r.Value, r.ID)
	case "power":
		err = power(r.ID)
	default:
		msg = "Unknown request"
	}
	if err != nil {
		msg = err.Error()
	}
	d, de := phoneDeck()
	if msg == "" {
		msg = de
	}
	out := map[string]any{
		"notifications": noteStatus(), "locked": pcLocked(),
		"error": msg, "deck": d, "audio": audioState(), "media": mediaState(), "claude": claudeState(),
		"addrs": pairHosts(), // lets the phone find the USB cable address
	}
	switch r.Op {
	case "art":
		out["art"] = mediaArt()
	case "notes":
		out["notes"] = noteList()
	case "mixer", "appvol", "appmute":
		out["mixer"] = appVolumes()
	case "screens", "bright":
		out["screens"] = screenList()
	}
	return out
}

// Art is the picture for what is playing, as a data address. It is sent only when asked for.
type Art struct {
	ID   string `json:"id"`
	Data string `json:"data"`
}
