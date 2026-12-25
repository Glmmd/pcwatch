//go:build linux

package main

// Linux desktop integration, matching the Windows build:
//   - a tray icon (StatusNotifierItem over D-Bus: KDE, GNOME with the AppIndicator extension, XFCE, ...)
//     with "Pair a phone", "Start at login" and "Quit";
//   - started by hand it opens the pairing QR page; started at login (-background) it stays quiet in the tray;
//   - first run asks whether to start at login; "yes" installs it for this user:
//     ~/.local/bin/pcwatch-agent, an app-menu entry, an icon and an XDG autostart entry.
// Nothing needs root and nothing is written outside the user's home.

import (
	"bytes"
	"fmt"
	"image"
	"image/color"
	"image/png"
	"io"
	"os"
	"os/exec"
	"path/filepath"
	"time"

	"fyne.io/systray"
)

const openPairOnLaunch = true

func home() string { h, _ := os.UserHomeDir(); return h }

func dataDir() string {
	if d := os.Getenv("XDG_DATA_HOME"); d != "" {
		return d
	}
	return filepath.Join(home(), ".local", "share")
}

func installedExe() string  { return filepath.Join(home(), ".local", "bin", "pcwatch-agent") }
func menuEntryPath() string { return filepath.Join(dataDir(), "applications", "pcwatch-agent.desktop") }
func iconPath() string {
	return filepath.Join(dataDir(), "icons", "hicolor", "64x64", "apps", "pcwatch-agent.png")
}
func autostartPath() string {
	d, _ := os.UserConfigDir()
	return filepath.Join(d, "autostart", "pcwatch-agent.desktop")
}
func legacyUnitPath() string { // older builds used a systemd user service
	d, _ := os.UserConfigDir()
	return filepath.Join(d, "systemd", "user", "pcwatch-agent.service")
}

// ---- dialogs (kdialog on KDE, zenity elsewhere, else a notification / the terminal) ----

func reportFatal(msg string) {
	fmt.Fprintln(os.Stderr, msg)
	switch {
	case have("kdialog"):
		_ = exec.Command("kdialog", "--title", "PC Watch agent", "--error", msg).Run()
	case have("zenity"):
		_ = exec.Command("zenity", "--error", "--title=PC Watch agent", "--no-markup", "--text="+msg).Run()
	case have("notify-send"):
		_ = exec.Command("notify-send", "-a", "PC Watch agent", "PC Watch agent", msg).Run()
	}
}

func notify(msg string) {
	if have("notify-send") {
		_ = exec.Command("notify-send", "-a", "PC Watch agent", "-i", iconPath(), "PC Watch agent", msg).Start()
	}
}

// askYesNo returns (answer, ok); ok is false when no dialog program is available.
func askYesNo(text string) (bool, bool) {
	var c *exec.Cmd
	switch {
	case have("kdialog"):
		c = exec.Command("kdialog", "--title", "PC Watch agent", "--yesno", text)
	case have("zenity"):
		c = exec.Command("zenity", "--question", "--title=PC Watch agent", "--no-markup", "--text="+text)
	default:
		return false, false
	}
	return c.Run() == nil, true
}

// ---- install / autostart ----

func autostartEnabled() bool { _, err := os.Stat(autostartPath()); return err == nil }

func desktopEntry(exe, extra string, autostart bool) string {
	s := "[Desktop Entry]\nType=Application\nName=PC Watch agent\n" +
		"Comment=Lets the PC Watch phone app monitor this computer\n" +
		"Exec=\"" + exe + "\"" + extra + "\nIcon=" + iconPath() + "\nTerminal=false\nCategories=System;Monitor;\n"
	if autostart {
		s += "X-GNOME-Autostart-enabled=true\nX-KDE-autostart-after=panel\n"
	}
	return s
}

func copyFile(src, dst string) error {
	in, err := os.Open(src)
	if err != nil {
		return err
	}
	defer in.Close()
	tmp := dst + ".new"
	out, err := os.OpenFile(tmp, os.O_CREATE|os.O_TRUNC|os.O_WRONLY, 0o755)
	if err != nil {
		return err
	}
	if _, err := io.Copy(out, in); err != nil {
		out.Close()
		return err
	}
	if err := out.Close(); err != nil {
		return err
	}
	return os.Rename(tmp, dst) // atomic: works even while the old copy is running
}

// installFiles copies the program to ~/.local/bin and adds the icon and app-menu entry.
func installFiles() error {
	exe, err := os.Executable()
	if err != nil {
		return err
	}
	exe, _ = filepath.EvalSymlinks(exe)
	dst := installedExe()
	if exe != dst {
		if err := os.MkdirAll(filepath.Dir(dst), 0o755); err != nil {
			return err
		}
		if err := copyFile(exe, dst); err != nil {
			return fmt.Errorf("copy to %s: %w", dst, err)
		}
	}
	_ = os.MkdirAll(filepath.Dir(iconPath()), 0o755)
	_ = os.WriteFile(iconPath(), iconPNG(64), 0o644)
	_ = os.MkdirAll(filepath.Dir(menuEntryPath()), 0o755)
	if err := os.WriteFile(menuEntryPath(), []byte(desktopEntry(dst, "", false)), 0o644); err != nil {
		return err
	}
	if have("update-desktop-database") {
		_ = exec.Command("update-desktop-database", filepath.Dir(menuEntryPath())).Run()
	}
	removeLegacyUnit()
	return nil
}

func setAutostart(on bool) error {
	if !on {
		if err := os.Remove(autostartPath()); err != nil && !os.IsNotExist(err) {
			return err
		}
		return nil
	}
	if err := installFiles(); err != nil {
		return err
	}
	_ = os.MkdirAll(filepath.Dir(autostartPath()), 0o755)
	return os.WriteFile(autostartPath(), []byte(desktopEntry(installedExe(), " -background", true)), 0o644)
}

func removeLegacyUnit() {
	if _, err := os.Stat(legacyUnitPath()); err == nil {
		_ = exec.Command("systemctl", "--user", "disable", "--now", "pcwatch-agent").Run()
		_ = os.Remove(legacyUnitPath())
		_ = exec.Command("systemctl", "--user", "daemon-reload").Run()
	}
}

func doInstall() {
	if err := setAutostart(true); err != nil {
		fmt.Println("install failed:", err)
		return
	}
	cfg.AutostartAsked = true
	saveConfig()
	fmt.Println("Installed for this user:")
	fmt.Println("  program:   ", installedExe())
	fmt.Println("  app menu:  ", menuEntryPath(), "(\"PC Watch agent\")")
	fmt.Println("  autostart: ", autostartPath(), "(starts in the tray at every login)")
	fmt.Println("Start it now from the app menu. If a firewall is active, allow TCP port", cfg.Port, "from your LAN only.")
}

func doUninstall() {
	removeLegacyUnit()
	for _, p := range []string{autostartPath(), menuEntryPath(), iconPath(), installedExe()} {
		_ = os.Remove(p)
	}
	fmt.Println("removed (autostart, app-menu entry, icon and", installedExe()+")")
	fmt.Println("the pairing token is kept in", cfgPath(), "- delete it too to forget paired phones")
}

// ---- tray ----

func runUI(background bool) {
	systray.Run(func() { onTrayReady(background) }, func() { os.Exit(0) })
}

func onTrayReady(background bool) {
	systray.SetIcon(iconPNG(64))
	systray.SetTitle("PC Watch agent")
	systray.SetTooltip(fmt.Sprintf("PC Watch agent - port %d", cfg.Port))

	head := systray.AddMenuItem("PC Watch agent", "")
	head.Disable()
	systray.AddSeparator()
	pair := systray.AddMenuItem("Pair a phone (show QR code)", "Opens the pairing QR code in your browser")
	auto := systray.AddMenuItemCheckbox("Start at login", "Start the agent in the tray when you log in", autostartEnabled())
	panel := systray.AddMenuItemCheckbox("Claude Code panel", "Show Claude Code sessions on the phone", claudeLinked())
	approve := systray.AddMenuItemCheckbox("Answer Claude prompts from phone", "Allow or deny permission requests from the phone", approvalsOn())
	notesItem := systray.AddMenuItemCheckbox("Show PC notifications on phone", "Send this PC's notifications to the paired phone", notesOn())
	edit := systray.AddMenuItem("Edit phone shortcuts", "Opens deck.json")
	systray.AddSeparator()
	quit := systray.AddMenuItem("Quit (stops monitoring)", "Stop the agent")

	go func() {
		for {
			select {
			case <-pair.ClickedCh:
				openPairPage()
			case <-auto.ClickedCh:
				want := !auto.Checked()
				if err := setAutostart(want); err != nil {
					reportFatal("Could not change the setting:\n" + err.Error())
					continue
				}
				if want {
					auto.Check()
					notify("Will start in the tray at every login. Also added to the app menu.")
				} else {
					auto.Uncheck()
				}
				cfg.AutostartAsked = true
				saveConfig()
			case <-panel.ClickedCh:
				exe := installedExe()
				if _, err := os.Stat(exe); err != nil {
					exe, _ = os.Executable()
				}
				note, err := claudeLink(!panel.Checked(), exe)
				if err != nil {
					reportFatal(err.Error())
					continue
				}
				if panel.Checked() {
					panel.Uncheck()
				} else {
					panel.Check()
					notify("Restart any running Claude Code sessions so they pick it up. " + note)
				}
			case <-notesItem.ClickedCh:
				want := !notesItem.Checked()
				setNotifications(want)
				if want {
					notesItem.Check()
				} else {
					notesItem.Uncheck()
				}
			case <-approve.ClickedCh:
				want := !approve.Checked()
				if want {
					yes, ok := askYesNo("Let your paired phone allow or deny Claude Code permission requests?\n\nAnyone holding the unlocked phone could then approve commands on this PC.")
					if !ok {
						reportFatal("No dialog program found. Run: pcwatch-agent -claude-approve on")
						continue
					}
					if !yes {
						continue
					}
				}
				setApprovals(want)
				if want {
					approve.Check()
				} else {
					approve.Uncheck()
				}
			case <-edit.ClickedCh:
				loadDeck()
				_ = openURL(deckPath())
			case <-quit.ClickedCh:
				systray.Quit()
				return
			}
		}
	}()

	// first run: ask once whether it should start at login (this also installs it into the app menu)
	if !cfg.AutostartAsked && !background {
		go func() {
			time.Sleep(3 * time.Second)
			yes, ok := askYesNo("Start the PC Watch agent automatically when you log in?\n\n" +
				"Yes also adds \"PC Watch agent\" to your app menu.\n" +
				"Choose No to start it yourself when you want. You can change this any time from the PC Watch icon in the system tray.")
			if !ok {
				return // no dialog program: ask again next time
			}
			if yes {
				if err := setAutostart(true); err != nil {
					reportFatal("Could not set up start at login:\n" + err.Error())
				} else {
					auto.Check()
				}
			}
			cfg.AutostartAsked = true
			saveConfig()
		}()
	}
}

// iconPNG draws the same icon as the Windows tray: a dark tile with a cyan border and a green activity line.
func iconPNG(n int) []byte {
	img := image.NewNRGBA(image.Rect(0, 0, n, n))
	k := float64(n) / 32
	cyan := color.NRGBA{0x00, 0xe5, 0xff, 0xff}
	dark := color.NRGBA{0x0a, 0x0f, 0x14, 0xff}
	green := color.NRGBA{0x39, 0xff, 0x88, 0xff}
	bw := int(k + 0.5) // border width
	cut := int(3*k + 0.5)
	for y := 0; y < n; y++ {
		for x := 0; x < n; x++ {
			dx, dy := min(x, n-1-x), min(y, n-1-y)
			switch {
			case dx+dy < cut:
			case dx < bw || dy < bw || dx+dy < cut+bw:
				img.Set(x, y, cyan)
			default:
				img.Set(x, y, dark)
			}
		}
	}
	pts := [][2]float64{{4, 21}, {10, 21}, {13, 9}, {17, 24}, {20, 14}, {23, 18}, {28, 18}}
	th := int(2*k + 0.5)
	for i := 0; i+1 < len(pts); i++ {
		for s := 0; s <= 200; s++ {
			t := float64(s) / 200
			x := int((pts[i][0] + (pts[i+1][0]-pts[i][0])*t) * k)
			y := int((pts[i][1] + (pts[i+1][1]-pts[i][1])*t) * k)
			for a := 0; a < th; a++ {
				for b := 0; b < th; b++ {
					img.Set(x+a, y+b, green)
				}
			}
		}
	}
	var buf bytes.Buffer
	_ = png.Encode(&buf, img)
	return buf.Bytes()
}
