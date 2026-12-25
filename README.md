# PC Watch

Monitor your computer from your phone over the local network (Wi-Fi/LAN, no cable).

* `agent/` - **pcwatch-agent**, a single-file program for the PC (Windows and Linux, written in Go).
* `app/` - **PC Watch**, a native QML app for **Ubuntu Touch 24.04** (`.click`, architecture `all`).

## PC side

1. Build the agent (`scripts/build-agent.sh`) or take it from the releases, copy it anywhere on the PC and run it.
   It prints three things: the PC's address(es), the port (8765) and a 10-character **pairing token**.
2. Make it start automatically: `pcwatch-agent.exe -install` (Windows, starts at sign-in) or
   `./pcwatch-agent-linux-amd64 -install` (Linux: copies itself to `~/.local/bin/pcwatch-agent`, adds
   "PC Watch agent" to the app menu and an XDG autostart entry; no root needed). `-uninstall` removes it.
   On first launch both versions also ask this in a dialog, and the tray icon has a "Start at login" switch.
   Linux tray: works on KDE, XFCE and others with a StatusNotifier tray (GNOME needs the AppIndicator extension).
   Launching it by hand opens the pairing QR page; launching it again while it runs just reopens that page.
3. Windows Firewall will ask once. Allow **Private networks only**.
4. Show the details again any time: `pcwatch-agent -show`. New token: `pcwatch-agent -new-token`.

What it costs the PC: about 10-25 MB of RAM, runs at lowest CPU priority, and does **no work at all**
while the phone is not asking (every sample is taken on demand). Only the busiest-programs list reads
the process table, and only while that tab is open.

Temperatures and fans:
* Linux: read directly from the kernel (`/sys/class/hwmon`), nothing to install.
* Windows: Windows itself does not expose fans. Run LibreHardwareMonitor, enable
  *Options > Remote Web Server* (port 8085) and the agent picks the sensors up automatically.

Security: the monitoring pages use the token over plain HTTP, so only use them on a network you trust. Controls and the
Claude Code panel go through `/api/s`, encrypted and authenticated (ChaCha20 + HMAC-SHA256, replay-protected) with a
256-bit key that only travels inside the pairing QR code.

## Phone side

Install the `.click` and open **PC Watch**. On first launch it opens the QR scanner:
point it at the code the agent opens on the PC (`pcwatch-agent -qr` shows it again any time).
The code carries the PC addresses, port and token; the app tries every address and keeps the one that answers.
Fallbacks: *Settings > Quick pairing* has a "paste pairing link" box (the link is printed by the agent and
shown on its pairing page), or type address + token by hand under *Your computer*.
The pairing page (`http://127.0.0.1:8765/pair`) is served to the PC itself only - never to the network.

Tabs: Overview (CPU/threads, RAM, temperatures, fans, storage, network, PC battery, history graphs),
Programs (busiest by CPU or memory), Alerts (live + history), Settings (limits, refresh speed).

Alerts: CPU, memory, temperature, disk and battery limits (must hold for 3 refreshes in a row),
PC stopped answering, and a fan reading 0 RPM while the PC is warm. Shown as an in-app banner plus
vibration while the app is open. (The system notification panel is not used: a tray-icon notification
attempt crashed the Lomiri shell on close, so it was removed.)

## Home, Deck, Claude and Today (v0.8)

Scan the QR code again after updating from a version older than 0.7: controls need the new key.

* **Home**: a panel of widgets. Presets (PhoneBox, Coding, Media, Monitor, Calm) or your own choice and order: tap the
  gear or hold a widget.
* **USB cable**: the app uses it whenever the PC answers on the phone's USB network (10.15.19.x), else Wi-Fi.
* **Notifications**: the PC's notifications on the phone. Off until ticked in the tray (*Show PC notifications on
  phone*) or `-notifications on`. Linux watches the session bus (not yet tested).
* **App volumes**: one slider per program (Deck page 2 or More). Linux needs `pactl`.
* **End a program** (More > Busiest programs) and **Restart / Shut down** (Deck page 2) take two taps.
* **Night clock**: dim clock between set hours and while the PC is locked (Settings).
* **Home**: hold a widget (or tap the gear) to drag it, resize it by its corner, add or remove widgets, or pick a
  preset. Single Deck buttons can be placed too (*+ Button*). Sideways and upright keep separate arrangements. The Claude Code widget shows the request, the current
  step and the previous ones. Notifications can be cleared one by one or all (only on the phone).
* **Deck**: now playing, volume, mic mute and shortcut buttons. Buttons are defined on the PC in `deck.json`
  (tray > *Edit phone shortcuts*); types `app`, `url`, `keys`, `lock`, `sleep`. The phone only sends a button's id.
* **Claude**: sessions, finished/waiting buzz, usage limits and context. Off until you tick *Claude Code panel* in the
  tray (or `-claude on`): that adds hooks and a status line to `~/.claude/settings.json` (backup:
  `settings.json.pcwatch-backup`). Limits and context come from the status line; an existing status line is kept.
  *Answer Claude prompts from phone* (or `-claude-approve on`) is a separate switch, off by default: a prompt waits
  45 s for the phone, then the PC asks as usual.
* **Today**: clock, weather (Open-Meteo), pomodoro, timer, notes. Timers only buzz while the app is open.
* Linux needs `ydotool` (Wayland) or `xdotool` (X11) for `keys` buttons. Not yet tested on a real Linux desktop.

## Building

* Agent: `scripts/build-agent.sh` (Go; see `agent/go.mod` for the version). Output goes to `dist/`.
* App: `PHONE=phablet@<phone-ip> PORT=8022 scripts/deploy-to-phone.sh` copies the app to the phone, runs
  `click build` there and installs it.

## Look and layout (v0.3)

* Settings > Look: **Glossy** (steel panels, chrome-gradient buttons with a shine and a sweeping sheen on tap),
  **Glass** (translucent, violet accent) or **Flat**. Applies instantly. Defined in `app/qml/Skin.qml`.
* Motion: pages cross-fade and a pill slides under the active tab. Live values (bars, numbers, graphs) update in one
  step: gliding them after every refresh made the phone redraw the whole screen ~25 times per refresh (v0.5.7: ~8% of
  a core at a 1 s refresh instead of ~56%). Lists keep their rows between refreshes and only update the values.
* Landscape: the tab bar becomes a left rail, Overview uses 2-3 columns, Programs uses a grid, Alerts shows
  status and history side by side, the scanner puts the viewfinder on the left.
* The phone remembers the PC (name + every address from the QR). It prefers the Wi-Fi/LAN address over a USB-cable
  address, and re-tries all remembered addresses by itself if the PC stops answering (e.g. new DHCP address).

## Temperatures and fans (what works without extra software)

* Windows, no install needed: NVIDIA GPU temperature (via `nvidia-smi`) and the ACPI thermal zone (a board/chassis sensor).
* CPU core/package temperatures and fan RPM on Windows need LibreHardwareMonitor (it loads a kernel driver, so it must run
  as administrator): run it, then *Options > Remote Web Server > Run* (port 8085). The agent switches to it automatically.
* Linux: everything comes from `/sys/class/hwmon` (plus `nvidia-smi` for NVIDIA GPUs).
* The phone shows one **Cooling** card: CPU, GPU and Board, each with its fan (CPU / GPU / SYS fan) when the PC
  reports one. The agent sends this ready-made as `cooling` in `/api/status` (older apps keep using `temps`/`fans`).
* Fan readings that are clearly wrong are hidden instead of shown as "stopped": if every fan reads 0 RPM while the CPU
  is at 65 °C or more, the agent remembers (`fansBroken` in its config) and stops reporting them. Seen on Xiaomi/Redmi
  laptops, whose `bitland_mifs` driver reports 0 RPM for spinning fans. Delete that line from
  `~/.config/pcwatch/config.json` to test again after a kernel update.
* A sleeping laptop NVIDIA GPU (runtime power management) is shown as "sleeping" and left alone: `nvidia-smi` would wake it.

Styles (Settings > Look): **Cyber** (AMOLED black, monospaced, neon cyan/amber/green, corner brackets - default),
Glossy, Glass, Flat.

## Home server tab (CasaOS)

The **Server** tab shows a CasaOS home server: CPU, temperature, memory, network speed, every drive's usage and the list
of apps with a running/stopped dot. Enter the address, username and password under *Settings > Home server (CasaOS)* and
press *Test connection*. The app logs in with `POST /v1/users/login` (token lasts about 3 h; it logs in again by itself) and
reads `/v1/sys/utilization`, `/v1/storage` and `/v2/app_management/web/appgrid` (tested on CasaOS 0.4.15).
It is read-only: nothing on the server is changed. The login is stored on the phone only (plain text in the app's settings file).
Alerts for the server reuse the limits from Settings (memory, temperature, disk) plus "server unreachable".
The server is polled every 5 s while the tab is open and every 20 s otherwise.
The tab scales to fit the screen like Overview; the apps are one summary card - tap it to open the full list.

## Credits and third-party code

* The Home panel and Deck design were inspired by [PhoneBox](https://github.com/ersinkoc/phonebox) (MIT).
* [jsQR](https://github.com/cozmo/jsQR) (Apache-2.0, `app/qml/jsQR.LICENSE`): QR decoding in the scanner.
* [gopsutil](https://github.com/shirou/gopsutil) (BSD-3-Clause) and [go-qrcode](https://github.com/skip2/go-qrcode) (MIT) in the agent.
* Weather data by [Open-Meteo](https://open-meteo.com/) (CC BY 4.0).

## License

MIT (see `LICENSE`).
