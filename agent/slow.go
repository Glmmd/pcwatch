package main

// Notes which reading made a status reply late, in slow.log next to the settings file.

import (
	"fmt"
	"os"
	"path/filepath"
	"sync"
	"time"
)

var (
	sampleWait = 2 * time.Second
	pending    chan struct{} // closed when the reading in progress is done; guarded by mu
	stepMu     sync.Mutex
	steps      []string // what is being read now, innermost last
)

// step runs f and records it if it was slow.
func step(name string, f func()) {
	stepMu.Lock()
	steps = append(steps, name)
	stepMu.Unlock()
	t := time.Now()
	defer func() {
		stepMu.Lock()
		steps = steps[:len(steps)-1]
		stepMu.Unlock()
		if d := time.Since(t); d >= sampleWait {
			noteSlow(fmt.Sprintf("%s took %.1f s", name, d.Seconds()))
		}
	}()
	f()
}

func currentStep() string {
	stepMu.Lock()
	defer stepMu.Unlock()
	if len(steps) == 0 {
		return "unknown"
	}
	return steps[len(steps)-1]
}

func timedNvidia() (t []Temp, f []Fan, ok bool) {
	step("nvidia-smi", func() { t, f, ok = readNvidia() })
	return
}

var slowMu sync.Mutex

func noteSlow(msg string) {
	slowMu.Lock()
	defer slowMu.Unlock()
	p := filepath.Join(filepath.Dir(cfgPath()), "slow.log")
	mode := os.O_APPEND
	if i, err := os.Stat(p); err == nil && i.Size() > 64<<10 {
		mode = os.O_TRUNC // keep it small: only recent entries matter
	}
	file, err := os.OpenFile(p, os.O_CREATE|os.O_WRONLY|mode, 0o600)
	if err != nil {
		return
	}
	defer file.Close()
	fmt.Fprintf(file, "%s  %s\n", time.Now().Format("2006-01-02 15:04:05"), msg)
}
