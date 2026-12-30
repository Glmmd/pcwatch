// pcwatch-agent: tiny system monitor and control deck for Windows and Linux.
// Does no work while idle: every sample is taken on demand when a client polls.
package main

import (
	"crypto/rand"
	"crypto/subtle"
	"encoding/json"
	"flag"
	"fmt"
	"net"
	"net/http"
	"os"
	"path/filepath"
	"runtime"
	"runtime/debug"
	"sort"
	"strconv"
	"strings"
	"sync"
	"time"

	"github.com/shirou/gopsutil/v4/cpu"
	"github.com/shirou/gopsutil/v4/disk"
	"github.com/shirou/gopsutil/v4/host"
	"github.com/shirou/gopsutil/v4/mem"
	gnet "github.com/shirou/gopsutil/v4/net"
	"github.com/shirou/gopsutil/v4/process"
)

type config struct {
	Token          string `json:"token"`
	Port           int    `json:"port"`
	AutostartAsked bool   `json:"autostartAsked"` // the "start at login?" question was already answered
	FansBroken     bool   `json:"fansBroken"`     // this PC's fan driver reports 0 RPM for spinning fans (see cooling.go)
	Key            string `json:"key"`            // 256-bit key for the encrypted channel (secure.go)
	Approvals      bool   `json:"approvals"`      // the phone may answer Claude Code permission prompts
	Notifications  bool   `json:"notifications"`  // the phone is shown this PC's notifications
}

func saveConfig() {
	// the approvals switch can be changed from the command line while the agent runs: keep what is on disk
	if b, err := os.ReadFile(cfgPath()); err == nil {
		var d config
		if json.Unmarshal(b, &d) == nil {
			cfg.Approvals = d.Approvals
			cfg.Notifications = d.Notifications
		}
	}
	writeConfig()
}

// cfgSwitchesRead picks up switches changed from the command line while the agent runs.
func cfgSwitchesRead() {
	if b, err := os.ReadFile(cfgPath()); err == nil {
		var d config
		if json.Unmarshal(b, &d) == nil {
			cfg.Notifications = d.Notifications
		}
	}
}

func writeConfig() {
	p := cfgPath()
	_ = os.MkdirAll(filepath.Dir(p), 0o700)
	j, _ := json.MarshalIndent(cfg, "", "  ")
	_ = os.WriteFile(p, j, 0o600)
}

type Temp struct {
	Name string  `json:"name"`
	C    float64 `json:"c"`
}
type Fan struct {
	Name string `json:"name"`
	RPM  int    `json:"rpm"`
}
type Disk struct {
	Mount   string  `json:"mount"`
	Total   uint64  `json:"total"`
	Used    uint64  `json:"used"`
	Percent float64 `json:"percent"`
	path    string  // real mount point (Mount is the display name)
}

// diskName: removable drives are shown by their name ("SSD", not "/run/media/user/SSD").
func diskName(mp string) string {
	for _, pre := range []string{"/run/media/", "/media/"} {
		if strings.HasPrefix(mp, pre) {
			parts := strings.Split(strings.TrimPrefix(mp, pre), "/")
			if len(parts) >= 2 { // /run/media/<user>/<label>
				return strings.Join(parts[1:], "/")
			}
			return parts[0]
		}
	}
	return mp
}

type Status struct {
	Host      string    `json:"host"`
	OS        string    `json:"os"`
	Uptime    uint64    `json:"uptime"`
	CPU       float64   `json:"cpu"`
	Cores     []float64 `json:"cores"`
	MemTotal  uint64    `json:"memTotal"`
	MemUsed   uint64    `json:"memUsed"`
	MemPct    float64   `json:"memPct"`
	SwapTotal uint64    `json:"swapTotal"`
	SwapUsed  uint64    `json:"swapUsed"`
	Disks     []Disk    `json:"disks"`
	NetRx     float64   `json:"netRx"` // bytes/s
	NetTx     float64   `json:"netTx"`
	Temps     []Temp    `json:"temps"`
	Fans      []Fan     `json:"fans"`
	Battery   int       `json:"battery"` // -1 = none
	Charging  bool      `json:"charging"`
	At        int64     `json:"at"`
	Sensors   string    `json:"sensors"` // where temps/fans came from
	Cooling   []Cool    `json:"cooling"` // CPU / GPU / board with their fans (what the phone shows)
}

var (
	firstRun bool
	cfg      config
	mu       sync.Mutex
	last     Status
	lastAt   time.Time
	lastRx   uint64
	lastTx   uint64
	lastNet  time.Time
	hostName string
	osName   string
)

func cfgPath() string {
	d, err := os.UserConfigDir()
	if err != nil {
		d = "."
	}
	return filepath.Join(d, "pcwatch", "config.json")
}

func loadConfig() {
	cfg = config{Port: 8765}
	p := cfgPath()
	if b, err := os.ReadFile(p); err == nil {
		_ = json.Unmarshal(b, &cfg)
	}
	if cfg.Port == 0 {
		cfg.Port = 8765
	}
	if len(cfg.Token) < 8 {
		const al = "abcdefghjkmnpqrstuvwxyz23456789" // no look-alikes: easy to type on a phone
		b := make([]byte, 10)
		_, _ = rand.Read(b)
		t := make([]byte, 10)
		for i := range b {
			t[i] = al[int(b[i])%len(al)]
		}
		cfg.Token = string(t)
		firstRun = true
		_ = os.MkdirAll(filepath.Dir(p), 0o700)
		saveConfig()
	}
	if len(cfg.Key) != 64 {
		cfg.Key = randHex(32)
		saveConfig()
	}
}

// One reading is taken at a time, in the background. A slow sensor or drive must not hold up the
// reply: the phone calls the PC offline after two requests without an answer.
func sample() Status {
	mu.Lock()
	if !lastAt.IsZero() && time.Since(lastAt) < 900*time.Millisecond {
		defer mu.Unlock()
		return last
	}
	if pending == nil {
		pending = make(chan struct{})
		go refresh(pending)
	}
	done, first := pending, lastAt.IsZero()
	mu.Unlock()
	if first {
		<-done // nothing to answer with yet
	} else {
		select {
		case <-done:
		case <-time.After(sampleWait):
			noteSlow("answered with the last reading, still waiting for: " + currentStep())
		}
	}
	mu.Lock()
	defer mu.Unlock()
	return last
}

func refresh(done chan struct{}) {
	s := collectStatus()
	mu.Lock()
	last, lastAt, pending = s, time.Now(), nil
	mu.Unlock()
	close(done)
}

// collectStatus reads everything once. Only refresh calls it, never two at a time.
func collectStatus() Status {
	now := time.Now()
	s := Status{Host: hostName, OS: osName, Battery: -1, At: now.Unix(),
		Disks: []Disk{}, Temps: []Temp{}, Fans: []Fan{}, Cores: []float64{}}
	step("uptime", func() {
		if up, err := host.Uptime(); err == nil {
			s.Uptime = up
		}
	})

	// CPU % is measured since the previous call, so after an idle gap prime it first.
	if now.Sub(lastAt) > 5*time.Second {
		_, _ = cpu.Percent(0, true)
		time.Sleep(400 * time.Millisecond)
	}
	var pc []float64
	var err error
	step("cpu", func() { pc, err = cpu.Percent(0, true) })
	if err == nil && len(pc) > 0 {
		s.Cores = pc
		var sum float64
		for _, v := range pc {
			sum += v
		}
		s.CPU = sum / float64(len(pc))
	}
	step("memory", func() {
		if vm, err := mem.VirtualMemory(); err == nil {
			s.MemTotal, s.MemUsed, s.MemPct = vm.Total, vm.Used, vm.UsedPercent
		}
		if sw, err := mem.SwapMemory(); err == nil {
			s.SwapTotal, s.SwapUsed = sw.Total, sw.Used
		}
	})
	var parts []disk.PartitionStat
	step("drive list", func() { parts, err = disk.Partitions(false) })
	if err == nil {
		// One entry per device: btrfs subvolumes and bind mounts show the same drive under many paths
		// ("/", "/home", "/var/log"...); keep the shortest path for it.
		byDev := map[string]int{}
		for _, p := range parts {
			key := p.Device
			if key == "" || !strings.HasPrefix(key, "/dev/") {
				key = p.Mountpoint // Windows drive letters, network shares...
			}
			if i, ok := byDev[key]; ok {
				if len(p.Mountpoint) < len(s.Disks[i].path) {
					s.Disks[i].path, s.Disks[i].Mount = p.Mountpoint, diskName(p.Mountpoint)
				}
				continue
			}
			var u *disk.UsageStat
			var err error
			step("drive "+p.Mountpoint, func() { u, err = disk.Usage(p.Mountpoint) })
			if err == nil && u.Total > 1<<30 {
				byDev[key] = len(s.Disks)
				s.Disks = append(s.Disks, Disk{diskName(p.Mountpoint), u.Total, u.Used, u.UsedPercent, p.Mountpoint})
			}
		}
	}
	var io []gnet.IOCountersStat
	step("network", func() { io, err = gnet.IOCounters(false) })
	if err == nil && len(io) > 0 {
		rx, tx := io[0].BytesRecv, io[0].BytesSent
		if !lastNet.IsZero() && now.Sub(lastNet) < 30*time.Second {
			dt := now.Sub(lastNet).Seconds()
			if rx >= lastRx {
				s.NetRx = float64(rx-lastRx) / dt
			}
			if tx >= lastTx {
				s.NetTx = float64(tx-lastTx) / dt
			}
		}
		lastRx, lastTx, lastNet = rx, tx, now
	}
	step("sensors", func() { readSensors(&s) })
	step("battery", func() { readBattery(&s) })
	return s
}

// ---- top processes (only computed when asked) ----
type procPrev struct {
	cpu float64
	at  time.Time
}

var (
	pmu     sync.Mutex
	pprev   = map[int32]procPrev{}
	pcache  []byte
	pcacheK string
	pcacheT time.Time
	kthread = map[int32]bool{}
)

type Proc struct {
	PID   int32   `json:"pid"`
	Name  string  `json:"name"`
	CPU   float64 `json:"cpu"`
	MemMB float64 `json:"memMB"`
}

func topProcs(sortBy string, n int) []byte {
	pmu.Lock()
	defer pmu.Unlock()
	key := sortBy + strconv.Itoa(n)
	if key == pcacheK && time.Since(pcacheT) < 2*time.Second {
		return pcache
	}
	ps, _ := process.Processes()
	// skip what is not a program: PID 0 and, on Linux, kernel threads (cached: a PID's kind never changes)
	live := make(map[int32]bool, len(ps))
	kept := ps[:0]
	for _, p := range ps {
		live[p.Pid] = true
		kt, ok := kthread[p.Pid]
		if !ok {
			kt = isKernelThread(p.Pid)
			kthread[p.Pid] = kt
		}
		if p.Pid != 0 && !kt {
			kept = append(kept, p)
		}
	}
	for pid := range kthread {
		if !live[pid] {
			delete(kthread, pid)
		}
	}
	ps = kept
	ncpu := float64(runtime.NumCPU())
	idle := time.Since(pcacheT) > 8*time.Second
	first := idle
	if idle {
		// CPU % needs two readings: take one now and the real one a moment later, so the first answer
		// after opening the tab is already sorted by actual CPU use (not all 0 %).
		pprev = make(map[int32]procPrev, len(ps))
		t0 := time.Now()
		for _, p := range ps {
			if t, err := p.Times(); err == nil {
				pprev[p.Pid] = procPrev{t.User + t.System, t0}
			}
		}
		time.Sleep(500 * time.Millisecond)
		idle = false
	}
	now := time.Now()
	next := make(map[int32]procPrev, len(ps))
	type row struct {
		p   *process.Process
		cpu float64
		mem uint64
	}
	rows := make([]row, 0, len(ps))
	for _, p := range ps {
		var r row
		r.p = p
		if t, err := p.Times(); err == nil {
			tot := t.User + t.System
			next[p.Pid] = procPrev{tot, now}
			if pv, ok := pprev[p.Pid]; ok && !idle {
				if dt := now.Sub(pv.at).Seconds(); dt > 0 && tot >= pv.cpu {
					r.cpu = (tot - pv.cpu) / dt / ncpu * 100
				}
			}
		}
		if sortBy == "mem" {
			if mi, err := p.MemoryInfo(); err == nil {
				r.mem = mi.RSS
			}
		}
		rows = append(rows, r)
	}
	pprev = next
	if sortBy == "mem" {
		sort.Slice(rows, func(i, j int) bool { return rows[i].mem > rows[j].mem })
	} else {
		sort.Slice(rows, func(i, j int) bool { return rows[i].cpu > rows[j].cpu })
	}
	if n > len(rows) {
		n = len(rows)
	}
	out := make([]Proc, 0, n)
	for _, r := range rows[:n] {
		name, _ := r.p.Name()
		m := r.mem
		if sortBy != "mem" {
			if mi, err := r.p.MemoryInfo(); err == nil {
				m = mi.RSS
			}
		}
		out = append(out, Proc{r.p.Pid, name, r.cpu, float64(m) / 1048576})
	}
	b, _ := json.Marshal(map[string]any{"sort": sortBy, "procs": out, "at": now.Unix(), "first": first})
	pcache, pcacheK, pcacheT = b, key, now
	return b
}

// ---- http ----
var (
	failMu sync.Mutex
	fails  = map[string]int{}
)

func auth(next http.HandlerFunc) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		ip, _, _ := net.SplitHostPort(r.RemoteAddr)
		t := r.Header.Get("X-Token")
		if t == "" {
			t = r.URL.Query().Get("t")
		}
		failMu.Lock()
		f := fails[ip]
		failMu.Unlock()
		if f >= 10 { // simple brute-force lockout until restart
			http.Error(w, "locked", http.StatusTooManyRequests)
			return
		}
		if subtle.ConstantTimeCompare([]byte(t), []byte(cfg.Token)) != 1 {
			failMu.Lock()
			fails[ip]++
			failMu.Unlock()
			time.Sleep(700 * time.Millisecond)
			http.Error(w, "unauthorized", http.StatusUnauthorized)
			return
		}
		w.Header().Set("Cache-Control", "no-store")
		w.Header().Set("Content-Type", "application/json")
		next(w, r)
	}
}

func lanIPs() []string {
	var out []string
	ifs, _ := net.Interfaces()
	for _, i := range ifs {
		if i.Flags&net.FlagUp == 0 || i.Flags&net.FlagLoopback != 0 {
			continue
		}
		as, _ := i.Addrs()
		for _, a := range as {
			if ipn, ok := a.(*net.IPNet); ok && ipn.IP.To4() != nil && !ipn.IP.IsLinkLocalUnicast() {
				out = append(out, ipn.IP.String())
			}
		}
	}
	return out
}

func main() {
	if len(os.Args) == 2 && (os.Args[1] == "hook" || os.Args[1] == "statusline") {
		claudeClient(os.Args[1]) // called by Claude Code
		return
	}
	show := flag.Bool("show", false, "print connection details and exit")
	install := flag.Bool("install", false, "start automatically at login")
	uninstall := flag.Bool("uninstall", false, "remove autostart")
	qr := flag.Bool("qr", false, "open the pairing QR page in the browser")
	reset := flag.Bool("new-token", false, "generate a new pairing token")
	background := flag.Bool("background", false, "start quietly in the tray (used by start-at-login)")
	claude := flag.String("claude", "", "on/off: show Claude Code sessions on the phone (edits Claude Code's settings)")
	approve := flag.String("claude-approve", "", "on/off: let the phone answer Claude Code permission prompts")
	notify := flag.String("notifications", "", "on/off: show this PC's notifications on the phone")
	flag.Parse()

	if *reset {
		_ = os.Remove(cfgPath())
	}
	loadConfig()
	if *claude == "on" || *claude == "off" {
		exe, _ := os.Executable()
		note, err := claudeLink(*claude == "on", exe)
		if err != nil {
			fmt.Println("Claude Code:", err)
			os.Exit(1)
		}
		fmt.Println("Claude Code panel is now", *claude, "- restart running Claude Code sessions.", note)
		return
	}
	if *approve == "on" || *approve == "off" {
		setApprovals(*approve == "on")
		fmt.Println("Answering Claude Code prompts from the phone is now", *approve)
		return
	}
	if *notify == "on" || *notify == "off" {
		setNotifications(*notify == "on")
		fmt.Println("Showing notifications on the phone is now", *notify)
		return
	}
	if *install {
		doInstall()
		return
	}
	if *uninstall {
		doUninstall()
		return
	}
	hi, _ := host.Info()
	if hi != nil {
		hostName = hi.Hostname
		osName = strings.TrimSpace(hi.Platform + " " + hi.PlatformVersion)
	}
	if n := prettyOSName(); n != "" {
		osName = n
	}
	if hostName == "" {
		hostName, _ = os.Hostname()
	}
	fmt.Printf("pcwatch-agent  host=%s  port=%d\n  token: %s\n", hostName, cfg.Port, cfg.Token)
	for _, ip := range lanIPs() {
		fmt.Printf("  address: %s:%d\n", ip, cfg.Port)
	}
	fmt.Printf("  pairing link: %s\n  QR code page: http://127.0.0.1:%d/pair   (run with -qr to open it)\n", pairLink(), cfg.Port)
	if *show {
		return
	}

	lowerPriority()
	debug.SetGCPercent(50)
	debug.SetMemoryLimit(48 << 20)

	// Already running? Starting it again just shows the pairing page instead of failing on the busy port.
	if agentRunning() {
		fmt.Println("PC Watch agent is already running - opening the pairing page.")
		if !*background {
			openPairPage()
		}
		return
	}

	mux := http.NewServeMux()
	registerPair(mux)
	registerClaude(mux)
	mux.HandleFunc("/api/s", secureHandler)
	if firstRun || *qr || (openPairOnLaunch && !*background) {
		go func() { time.Sleep(1200 * time.Millisecond); openPairPage() }()
	}
	mux.HandleFunc("/api/ping", func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Type", "application/json")
		fmt.Fprint(w, `{"app":"pcwatch"}`)
	})
	mux.HandleFunc("/api/status", auth(func(w http.ResponseWriter, r *http.Request) {
		_ = json.NewEncoder(w).Encode(sample())
	}))
	mux.HandleFunc("/api/procs", auth(func(w http.ResponseWriter, r *http.Request) {
		n, _ := strconv.Atoi(r.URL.Query().Get("n"))
		if n < 1 || n > 30 {
			n = 10
		}
		s := r.URL.Query().Get("sort")
		if s != "mem" {
			s = "cpu"
		}
		_, _ = w.Write(topProcs(s, n))
	}))
	srv := &http.Server{
		Addr:              fmt.Sprintf(":%d", cfg.Port),
		Handler:           mux,
		ReadHeaderTimeout: 5 * time.Second,
		// the phone sometimes sends a request's headers and never its body; waiting for it for ever
		// keeps one of the app's 6 connections busy, and with all 6 gone it stops talking to us
		ReadTimeout:  10 * time.Second,
		WriteTimeout: 15 * time.Second,
		IdleTimeout:  30 * time.Second,
	}
	// One request per connection. The phone's Qt keeps at most 6 to us and once stopped sending with all
	// 6 still open (answered, never reused); closing after each reply leaves nothing to pile up.
	srv.SetKeepAlivesEnabled(false)
	go func() {
		if err := srv.ListenAndServe(); err != nil {
			reportFatal(fmt.Sprintf("PC Watch agent could not listen on port %d.\n\n%v\n\nIs it already running? Look for its icon in the system tray.", cfg.Port, err))
			os.Exit(1)
		}
	}()
	runUI(*background) // Windows/Linux: tray icon (blocks until Quit); elsewhere: just keeps running
}

// agentRunning reports whether a PC Watch agent already answers on our port on this PC.
func agentRunning() bool {
	c := http.Client{Timeout: 1500 * time.Millisecond}
	r, err := c.Get(fmt.Sprintf("http://127.0.0.1:%d/api/ping", cfg.Port))
	if err != nil {
		return false
	}
	defer r.Body.Close()
	var v struct{ App string }
	return json.NewDecoder(r.Body).Decode(&v) == nil && v.App == "pcwatch"
}
