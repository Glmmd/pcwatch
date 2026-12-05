//go:build windows

package main

import (
	"bytes"
	"encoding/binary"
	"fmt"
	"os"
	"time"

	"github.com/getlantern/systray"
)

// runUI shows the tray icon and blocks until the user picks Quit.
func runUI() {
	systray.Run(onTrayReady, func() { os.Exit(0) })
}

func onTrayReady() {
	systray.SetIcon(makeICO())
	systray.SetTitle("PC Watch")
	systray.SetTooltip(fmt.Sprintf("PC Watch agent - port %d", cfg.Port))

	head := systray.AddMenuItem("PC Watch agent", "")
	head.Disable()
	systray.AddSeparator()
	pair := systray.AddMenuItem("Pair a phone (show QR code)", "Opens the pairing QR code in your browser")
	auto := systray.AddMenuItemCheckbox("Start with Windows", "Launch the agent automatically when you sign in", autostartEnabled())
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
					msgBox("PC Watch agent", "Could not change the setting:\n"+err.Error(), mbIconError)
					continue
				}
				if want {
					auto.Check()
				} else {
					auto.Uncheck()
				}
				cfg.AutostartAsked = true
				saveConfig()
			case <-quit.ClickedCh:
				systray.Quit()
				return
			}
		}
	}()

	// first run: let the user choose whether it starts with Windows
	if !cfg.AutostartAsked {
		go func() {
			time.Sleep(3 * time.Second)
			yes := askYesNo("PC Watch agent",
				"Start the PC Watch agent automatically when you sign in to Windows?\n\n"+
					"Choose No to start it yourself when you want. You can change this any time from the PC Watch icon in the system tray (bottom-right, maybe behind the ^ arrow).")
			if yes {
				if setAutostart(true) == nil {
					auto.Check()
				}
			}
			cfg.AutostartAsked = true
			saveConfig()
		}()
	}
}

// makeICO draws a small dark tile with a green activity line and returns it as a 32-bit ICO.
func makeICO() []byte {
	const n = 32
	px := make([]byte, n*n*4) // BGRA, top-down for now
	set := func(x, y int, r, g, b, a byte) {
		if x < 0 || y < 0 || x >= n || y >= n {
			return
		}
		i := (y*n + x) * 4
		px[i], px[i+1], px[i+2], px[i+3] = b, g, r, a
	}
	// rounded dark tile with a cyan border
	for y := 0; y < n; y++ {
		for x := 0; x < n; x++ {
			dx, dy := x, y
			if dx > n-1-dx {
				dx = n - 1 - dx
			}
			if dy > n-1-dy {
				dy = n - 1 - dy
			}
			if dx+dy < 3 {
				continue // clipped corner
			}
			if x == 0 || y == 0 || x == n-1 || y == n-1 || (dx+dy == 3) {
				set(x, y, 0x00, 0xe5, 0xff, 0xff)
			} else {
				set(x, y, 0x0a, 0x0f, 0x14, 0xff)
			}
		}
	}
	// activity line
	pts := [][2]int{{4, 21}, {10, 21}, {13, 9}, {17, 24}, {20, 14}, {23, 18}, {28, 18}}
	for i := 0; i+1 < len(pts); i++ {
		x0, y0, x1, y1 := pts[i][0], pts[i][1], pts[i+1][0], pts[i+1][1]
		steps := 40
		for s := 0; s <= steps; s++ {
			x := x0 + (x1-x0)*s/steps
			y := y0 + (y1-y0)*s/steps
			set(x, y, 0x39, 0xff, 0x88, 0xff)
			set(x, y+1, 0x39, 0xff, 0x88, 0xff)
		}
	}

	var dib bytes.Buffer
	_ = binary.Write(&dib, binary.LittleEndian, struct {
		Size                uint32
		W, H                int32
		Planes, Bits        uint16
		Compression, ImgLen uint32
		XPPM, YPPM          int32
		Used, Important     uint32
	}{40, n, n * 2, 1, 32, 0, 0, 0, 0, 0, 0}) // height is doubled in ICO (XOR + AND mask)
	for y := n - 1; y >= 0; y-- { // bottom-up rows
		dib.Write(px[y*n*4 : (y+1)*n*4])
	}
	dib.Write(make([]byte, n*(n/8))) // AND mask: all zero = use the alpha channel

	var ico bytes.Buffer
	_ = binary.Write(&ico, binary.LittleEndian, [3]uint16{0, 1, 1}) // reserved, type=icon, count=1
	ico.Write([]byte{n, n, 0, 0})                                   // w, h, colours, reserved
	_ = binary.Write(&ico, binary.LittleEndian, struct {
		Planes, Bits uint16
		Size, Offset uint32
	}{1, 32, uint32(dib.Len()), 22})
	ico.Write(dib.Bytes())
	return ico.Bytes()
}
