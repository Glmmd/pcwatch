package main

// Adds or removes PC Watch's entries in Claude Code's user settings. Only the user runs this
// (tray menu or -claude on/off); everything else in the file is kept and a backup is written first.

import (
	"bytes"
	"encoding/json"
	"errors"
	"os"
	"path/filepath"
	"strings"
)

var claudeEvents = []string{"SessionStart", "SessionEnd", "UserPromptSubmit", "PreToolUse", "PostToolUse", "Notification", "Stop", "PermissionRequest"}

func claudeSettingsPath() string {
	d := os.Getenv("CLAUDE_CONFIG_DIR")
	if d == "" {
		h, _ := os.UserHomeDir()
		d = filepath.Join(h, ".claude")
	}
	return filepath.Join(d, "settings.json")
}

func readClaudeSettings() (map[string]any, []byte, error) {
	b, err := os.ReadFile(claudeSettingsPath())
	if errors.Is(err, os.ErrNotExist) {
		return map[string]any{}, nil, nil
	}
	if err != nil {
		return nil, nil, err
	}
	m := map[string]any{}
	d := json.NewDecoder(bytes.NewReader(bytes.TrimPrefix(b, []byte("\uFEFF"))))
	d.UseNumber()
	if err := d.Decode(&m); err != nil || m == nil {
		return nil, nil, errors.New(claudeSettingsPath() + " is not valid JSON; nothing was changed")
	}
	return m, b, nil
}

func isOurHook(h any) bool {
	m, _ := h.(map[string]any)
	cmd, _ := m["command"].(string)
	args, _ := m["args"].([]any)
	return strings.Contains(strings.ToLower(filepath.Base(cmd)), "pcwatch") && len(args) == 1 && args[0] == "hook"
}

func isOurStatusline(v any) bool {
	m, _ := v.(map[string]any)
	c, _ := m["command"].(string)
	return strings.Contains(strings.ToLower(c), "pcwatch") && strings.HasSuffix(c, " statusline")
}

// stripOurs removes our handlers and any group or event that becomes empty because of it.
func stripOurs(hooks map[string]any) {
	for ev, v := range hooks {
		groups, ok := v.([]any)
		if !ok {
			continue
		}
		var keep []any
		for _, g := range groups {
			gm, ok := g.(map[string]any)
			hs, ok2 := gm["hooks"].([]any)
			if !ok || !ok2 {
				keep = append(keep, g)
				continue
			}
			var rest []any
			for _, h := range hs {
				if !isOurHook(h) {
					rest = append(rest, h)
				}
			}
			if len(rest) == len(hs) {
				keep = append(keep, g)
			} else if len(rest) > 0 {
				gm["hooks"] = rest
				keep = append(keep, gm)
			}
		}
		if len(keep) == 0 {
			delete(hooks, ev)
		} else {
			hooks[ev] = keep
		}
	}
}

// claudeLink connects or disconnects Claude Code. note explains anything that was left alone.
func claudeLink(on bool, exe string) (note string, err error) {
	m, old, err := readClaudeSettings()
	if err != nil {
		return "", err
	}
	hooks, ok := m["hooks"].(map[string]any)
	if !ok {
		if m["hooks"] != nil {
			return "", errors.New(`"hooks" in settings.json has an unexpected form; nothing was changed`)
		}
		hooks = map[string]any{}
	}
	stripOurs(hooks)
	if isOurStatusline(m["statusLine"]) {
		delete(m, "statusLine")
	}
	exe = filepath.ToSlash(exe)
	if on {
		for _, ev := range claudeEvents {
			t := 10
			if ev == "PermissionRequest" {
				t = 60
			}
			g, _ := hooks[ev].([]any)
			hooks[ev] = append(g, map[string]any{"hooks": []any{map[string]any{"type": "command", "command": exe, "args": []any{"hook"}, "timeout": t}}})
		}
		if m["statusLine"] == nil {
			m["statusLine"] = map[string]any{"type": "command", "command": `"` + exe + `" statusline`}
		} else {
			note = "You already have a Claude Code status line, so it was kept. The phone will not show how full each session's context is."
		}
	}
	if len(hooks) > 0 {
		m["hooks"] = hooks
	} else {
		delete(m, "hooks")
	}
	p := claudeSettingsPath()
	if err := os.MkdirAll(filepath.Dir(p), 0o700); err != nil {
		return "", err
	}
	if old != nil {
		if err := os.WriteFile(p+".pcwatch-backup", old, 0o600); err != nil {
			return "", err
		}
	}
	var out bytes.Buffer
	e := json.NewEncoder(&out)
	e.SetEscapeHTML(false)
	e.SetIndent("", "  ")
	if err := e.Encode(m); err != nil {
		return "", err
	}
	tmp := p + ".pcwatch-tmp"
	if err := os.WriteFile(tmp, out.Bytes(), 0o600); err != nil {
		return "", err
	}
	return note, os.Rename(tmp, p)
}

func claudeLinked() bool {
	m, _, err := readClaudeSettings()
	if err != nil {
		return false
	}
	hooks, _ := m["hooks"].(map[string]any)
	groups, _ := hooks["PermissionRequest"].([]any)
	for _, g := range groups {
		gm, _ := g.(map[string]any)
		hs, _ := gm["hooks"].([]any)
		for _, h := range hs {
			if isOurHook(h) {
				return true
			}
		}
	}
	return false
}

func setApprovals(on bool) {
	cfgSwitchesRead()
	cfg.Approvals = on
	writeConfig()
}
