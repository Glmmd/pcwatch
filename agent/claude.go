package main

// Claude Code panel. Claude Code's hooks and status line call "pcwatch-agent hook" / "statusline",
// which hand the event to the running agent over loopback. Nothing is read from Claude's sign-in
// files and nothing is sent anywhere but to the paired phone.
//
// Answering permission prompts from the phone is a separate switch that is off by default. When it is
// on and a phone is watching, a prompt waits up to 45 s for the phone; with no answer the hook returns
// nothing and Claude Code asks on the PC as usual.

import (
	"bytes"
	"crypto/hmac"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"os"
	"path/filepath"
	"sort"
	"strings"
	"sync"
	"time"
	"unicode"
)

const (
	promptWait = 45 * time.Second
	phoneGone  = 10 * time.Second
	maxDetail  = 1500 // longer requests are not offered: nobody should approve what they cannot fully read
)

type session struct {
	ID      string   `json:"id"`
	Project string   `json:"project"`
	State   string   `json:"state"` // idle | working | waiting | done
	Tool    string   `json:"tool"`
	Last    string   `json:"last"`
	Context int      `json:"context"` // % of the context window used, -1 = unknown
	Updated int64    `json:"updated"`
	Ask     string   `json:"ask"`   // what the user asked for, shortened
	Doing   string   `json:"doing"` // the step in progress, in a few words
	Steps   []string `json:"steps"` // the steps before it, newest first
}

type prompt struct {
	ID      string      `json:"id"`
	Session string      `json:"session"`
	Project string      `json:"project"`
	Tool    string      `json:"tool"`
	Detail  string      `json:"detail"`
	Expires int64       `json:"expires"`
	answer  chan string // "allow", "deny" or "" (leave it to the PC)
}

type limit struct {
	Used   float64 `json:"used_percentage"`
	Resets int64   `json:"resets_at"`
}

var (
	clMu     sync.Mutex
	sessions = map[string]*session{}
	prompts  = map[string]*prompt{}
	fiveHour *limit
	sevenDay *limit
	lastSeen time.Time
)

func phoneSeen() {
	clMu.Lock()
	lastSeen = time.Now()
	clMu.Unlock()
}

// approvalsOn is read from disk each time so "-claude-approve off" works on a running agent.
func approvalsOn() bool {
	var c config
	b, err := os.ReadFile(cfgPath())
	return err == nil && json.Unmarshal(b, &c) == nil && c.Approvals
}

// clean removes control and invisible format characters that could disguise what a command does.
func clean(s string, n int) string {
	s = strings.Map(func(r rune) rune {
		if r == '\n' || r == '\t' {
			return r
		}
		if unicode.IsControl(r) || unicode.Is(unicode.Cf, r) {
			return '\uFFFD'
		}
		return r
	}, s)
	if r := []rune(s); n > 0 && len(r) > n {
		return string(r[:n]) + "…"
	}
	return s
}

type hookInput struct {
	Session  string         `json:"session_id"`
	Cwd      string         `json:"cwd"`
	Event    string         `json:"hook_event_name"`
	Tool     string         `json:"tool_name"`
	Input    map[string]any `json:"tool_input"`
	Last     string         `json:"last_assistant_message"`
	NoteType string         `json:"notification_type"`
	Prompt   string         `json:"prompt"`
}

// dropPrompts (clMu held) releases prompts of a session that moved on, i.e. was answered at the PC.
func dropPrompts(sid, tool string) {
	for id, p := range prompts {
		if p.Session == sid && (tool == "" || p.Tool == tool) {
			delete(prompts, id)
			select {
			case p.answer <- "":
			default:
			}
		}
	}
}

func touch(in hookInput) *session {
	s := sessions[in.Session]
	if s == nil {
		s = &session{ID: in.Session, State: "idle", Context: -1}
		sessions[in.Session] = s
	}
	if s.Project == "" && in.Cwd != "" {
		s.Project = filepath.Base(strings.ReplaceAll(in.Cwd, "\\", "/"))
	}
	s.Updated = time.Now().Unix()
	return s
}

// stepText says in a few words what a tool call is about.
func stepText(in hookInput) string {
	str := func(k string) string { v, _ := in.Input[k].(string); return v }
	file := func(p string) string { return filepath.Base(strings.ReplaceAll(p, "\\", "/")) }
	text := ""
	switch {
	case str("description") != "":
		text = str("description")
	case str("command") != "":
		text = str("command")
	case str("file_path") != "":
		text = file(str("file_path"))
	case str("pattern") != "":
		text = str("pattern")
	case str("query") != "":
		text = str("query")
	case str("url") != "":
		text = str("url")
	}
	name := in.Tool
	if i := strings.LastIndex(name, "__"); i >= 0 { // mcp__server__tool
		name = name[i+2:]
	}
	if text == "" {
		return name
	}
	return name + ": " + clean(strings.Join(strings.Fields(text), " "), 140)
}

// step (clMu held) moves the step in progress into the history and starts the next one.
func (s *session) step(text string) {
	if s.Doing != "" && s.Doing != text {
		// a new slice each time: claudeState hands copies of the session to the encoder
		s.Steps = append([]string{s.Doing}, s.Steps...)
		if len(s.Steps) > 5 {
			s.Steps = s.Steps[:5]
		}
	}
	s.Doing = text
}

// handleHook records the event; for a permission request it may return a decision to print.
func handleHook(in hookInput, gone <-chan struct{}) []byte {
	if in.Session == "" {
		return nil
	}
	clMu.Lock()
	if in.Event == "SessionEnd" {
		dropPrompts(in.Session, "")
		delete(sessions, in.Session)
		clMu.Unlock()
		return nil
	}
	s := touch(in)
	switch in.Event {
	case "UserPromptSubmit":
		s.State, s.Tool, s.Last = "working", "", ""
		// automatic messages arrive the same way, wrapped in <tags>: keep showing what the user asked
		if ask := strings.Join(strings.Fields(in.Prompt), " "); !strings.HasPrefix(ask, "<") {
			s.Ask = clean(ask, 200)
		}
		s.Doing, s.Steps = "", nil
		dropPrompts(s.ID, "")
	case "PreToolUse":
		s.State, s.Tool = "working", in.Tool
		s.step(stepText(in))
	case "PostToolUse":
		s.State, s.Tool = "working", in.Tool
		dropPrompts(s.ID, in.Tool)
	case "Notification":
		if in.NoteType == "permission_prompt" {
			s.State = "waiting"
		} else if in.NoteType == "idle_prompt" {
			s.State = "done"
		}
	case "Stop":
		s.State, s.Tool, s.Last = "done", "", clean(in.Last, 400)
		s.step("")
		dropPrompts(s.ID, "")
	case "PermissionRequest":
		s.State, s.Tool = "waiting", in.Tool
		s.step(stepText(in))
	}
	if in.Event != "PermissionRequest" || !approvalsOn() || time.Since(lastSeen) > phoneGone ||
		in.Tool == "AskUserQuestion" || in.Tool == "ExitPlanMode" { // these need more than yes/no
		clMu.Unlock()
		return nil
	}
	detail := describe(in)
	if len(detail) > maxDetail {
		clMu.Unlock()
		return nil
	}
	p := &prompt{ID: randHex(8), Session: s.ID, Project: s.Project, Tool: in.Tool, Detail: detail,
		Expires: time.Now().Add(promptWait).Unix(), answer: make(chan string, 1)}
	prompts[p.ID] = p
	clMu.Unlock()

	defer func() {
		clMu.Lock()
		delete(prompts, p.ID)
		clMu.Unlock()
	}()
	deadline := time.After(promptWait)
	tick := time.NewTicker(time.Second)
	defer tick.Stop()
	for {
		select {
		case a := <-p.answer:
			return decision(a)
		case <-deadline:
			return nil
		case <-gone:
			return nil
		case <-tick.C:
			clMu.Lock()
			lost := time.Since(lastSeen) > phoneGone
			clMu.Unlock()
			if lost {
				return nil
			}
		}
	}
}

// describe shows everything that will happen: the command itself, or every argument.
func describe(in hookInput) string {
	if c, ok := in.Input["command"].(string); ok {
		return clean(c, 0)
	}
	b := &bytes.Buffer{}
	e := json.NewEncoder(b)
	e.SetEscapeHTML(false)
	e.SetIndent("", " ")
	_ = e.Encode(in.Input)
	return clean(strings.TrimSpace(b.String()), 0)
}

func decision(a string) []byte {
	if a != "allow" && a != "deny" {
		return nil
	}
	d := map[string]any{"behavior": a}
	if a == "deny" {
		d["message"] = "Denied from the phone (PC Watch)."
	}
	b, _ := json.Marshal(map[string]any{"hookSpecificOutput": map[string]any{"hookEventName": "PermissionRequest", "decision": d}})
	return b
}

func answerPrompt(id string, allow bool) string {
	clMu.Lock()
	defer clMu.Unlock()
	p := prompts[id]
	if p == nil || !approvalsOn() {
		return "That request is no longer waiting - check the PC"
	}
	delete(prompts, id)
	a := "deny"
	if allow {
		a = "allow"
	}
	p.answer <- a
	if s := sessions[p.Session]; s != nil {
		s.State = "working"
	}
	return ""
}

func handleStatusline(b []byte) {
	var in struct {
		Session string `json:"session_id"`
		Cwd     string `json:"cwd"`
		Context struct {
			Used *float64 `json:"used_percentage"`
		} `json:"context_window"`
		Limits struct {
			Five  *limit `json:"five_hour"`
			Seven *limit `json:"seven_day"`
		} `json:"rate_limits"`
	}
	if json.Unmarshal(b, &in) != nil || in.Session == "" {
		return
	}
	clMu.Lock()
	defer clMu.Unlock()
	s := touch(hookInput{Session: in.Session, Cwd: in.Cwd})
	if in.Context.Used != nil {
		s.Context = int(*in.Context.Used)
	}
	if in.Limits.Five != nil {
		fiveHour = in.Limits.Five
	}
	if in.Limits.Seven != nil {
		sevenDay = in.Limits.Seven
	}
}

func claudeState() map[string]any {
	linked := claudeLinked()
	approve := approvalsOn()
	clMu.Lock()
	defer clMu.Unlock()
	list := []session{}
	for id, s := range sessions {
		if time.Since(time.Unix(s.Updated, 0)) > 12*time.Hour {
			delete(sessions, id)
			continue
		}
		list = append(list, *s)
	}
	sort.Slice(list, func(i, j int) bool { return list[i].Updated > list[j].Updated })
	if len(list) > 8 {
		list = list[:8]
	}
	ps := []prompt{}
	for _, p := range prompts {
		ps = append(ps, *p)
	}
	sort.Slice(ps, func(i, j int) bool { return ps[i].Expires < ps[j].Expires })
	// a limit whose reset time has passed is stale
	fresh := func(l *limit) *limit {
		if l != nil && l.Resets > 0 && l.Resets < time.Now().Unix() {
			return nil
		}
		return l
	}
	return map[string]any{"linked": linked, "approvals": approve, "sessions": list, "prompts": ps,
		"fiveHour": fresh(fiveHour), "sevenDay": fresh(sevenDay), "now": time.Now().Unix()}
}

// ---- loopback endpoints used by the hook and statusline commands ----
func localSecret() string { return hex.EncodeToString(derive("local")) }

func registerClaude(mux *http.ServeMux) {
	local := func(f func(w http.ResponseWriter, r *http.Request, body []byte)) http.HandlerFunc {
		return func(w http.ResponseWriter, r *http.Request) {
			if !isLoopback(r) || !hmac.Equal([]byte(r.Header.Get("X-PCWatch")), []byte(localSecret())) {
				http.NotFound(w, r)
				return
			}
			b, _ := io.ReadAll(io.LimitReader(r.Body, 8<<20))
			f(w, r, b)
		}
	}
	mux.HandleFunc("/claude/hook", local(func(w http.ResponseWriter, r *http.Request, b []byte) {
		var in hookInput
		if json.Unmarshal(b, &in) != nil {
			return
		}
		// waiting for the phone takes longer than the server's normal write timeout
		_ = http.NewResponseController(w).SetWriteDeadline(time.Now().Add(promptWait + 10*time.Second))
		_, _ = w.Write(handleHook(in, r.Context().Done()))
	}))
	mux.HandleFunc("/claude/status", local(func(_ http.ResponseWriter, _ *http.Request, b []byte) { handleStatusline(b) }))
}

// claudeClient is "pcwatch-agent hook" and "pcwatch-agent statusline". It must never break
// Claude Code, so every problem ends silently with success.
func claudeClient(kind string) {
	in, err := io.ReadAll(io.LimitReader(os.Stdin, 8<<20))
	if err != nil {
		return
	}
	b, err := os.ReadFile(cfgPath())
	if err != nil || json.Unmarshal(b, &cfg) != nil || cfg.Key == "" {
		return
	}
	path, wait := "hook", promptWait+10*time.Second
	if kind == "statusline" {
		path, wait = "status", time.Second
		var s struct {
			Model struct {
				Name string `json:"display_name"`
			} `json:"model"`
			Context struct {
				Used float64 `json:"used_percentage"`
			} `json:"context_window"`
		}
		if json.Unmarshal(in, &s) == nil {
			fmt.Printf("%s | context %.0f%%\n", s.Model.Name, s.Context.Used)
		}
	}
	req, err := http.NewRequest("POST", fmt.Sprintf("http://127.0.0.1:%d/claude/%s", cfg.Port, path), bytes.NewReader(in))
	if err != nil {
		return
	}
	req.Header.Set("X-PCWatch", localSecret())
	c := http.Client{Timeout: wait, Transport: &http.Transport{Proxy: nil}}
	res, err := c.Do(req)
	if err != nil {
		return
	}
	defer res.Body.Close()
	if res.StatusCode == 200 && kind == "hook" {
		_, _ = io.Copy(os.Stdout, res.Body)
	}
}
