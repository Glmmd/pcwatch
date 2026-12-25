//go:build !windows && !linux

package main

import (
	"fmt"
	"os"
)

const openPairOnLaunch = false

func reportFatal(msg string) { fmt.Fprintln(os.Stderr, msg) }

// no tray here: the agent simply keeps running
func runUI(background bool) { select {} }

func doInstall()   { fmt.Println("-install is not supported on this system") }
func doUninstall() { fmt.Println("-uninstall is not supported on this system") }
