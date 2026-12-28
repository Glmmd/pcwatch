# PC Watch

Turn an Ubuntu Touch phone into a desk panel for your computer: monitor it, control media and volume, press shortcut
buttons, follow Claude Code and see the PC's notifications. It works over your own Wi-Fi/LAN or a USB cable.

<a href="https://open-store.io/app/pcwatch.mojito"><img src="https://open-store.io/badges/en_US.svg" alt="Get it on the OpenStore" height="56"></a>

* **pcwatch-agent** (`agent/`): a small single-file program that runs on the PC (Windows or Linux).
* **PC Watch** (`app/`): the app on the phone (Ubuntu Touch 24.04).

## New in 0.17

* **What is playing:** the Media widget shows the cover art, or the icon of the app that is playing.
* **Seek bar:** drag it to jump to another point on the PC.

Both need the 0.17 agent on the PC.

## New in 0.16

* **Deck your way:** hold a button to move, resize, recolour or remove it, and spread buttons over pages.
* **Analog clock** widget for Home.

Also since 0.12:

* **Door camera (Home Assistant):** a **Camera** widget on Home, and live video with sound when you tap it.
* **Motion alert:** red edges, a sound and vibration when your Home Assistant motion sensor sees something.
* **App sounds,** which you can turn off.
* **Sleep PC** works from the Home **Shortcuts** widget too (tap twice).
* **USB cable:** the app now looks for the cable even when it is not on screen.

From 0.12: a **Brightness** widget (a slider for each monitor) and full screen without the phone's top bar.

## Screenshots

| Home | Arranging Home |
|---|---|
| ![Home screen with widgets and buttons](screenshots/home-v0111.png) | ![Moving and resizing widgets](screenshots/home-editing-v0111.png) |
| **Overview** | **Deck** |
| ![PC overview](screenshots/overview-v0111.png) | ![Shortcut buttons](screenshots/deck-v0111.png) |
| **More** | |
| ![More page](screenshots/more-v0111.png) | |

<img src="screenshots/home-upright-v0111.png" alt="Home screen held upright" width="320">

### Themes

Choose one under *Settings > Look*.

| Panel (default) | Cyber |
|---|---|
| ![Panel theme](screenshots/look-panel-v0111.png) | ![Cyber theme](screenshots/look-cyber-v0111.png) |
| **Glossy** | **Glass** |
| ![Glossy theme](screenshots/look-glossy-v0111.png) | ![Glass theme](screenshots/look-glass-v0111.png) |
| **Flat** | |
| ![Flat theme](screenshots/look-flat-v0111.png) | |

## What the app does on the phone

The phone shows what the PC is doing and lets you control it. The bar with **Home**, **Overview**, **Deck**
and **More** is at the side when the phone is sideways and at the bottom when it is upright. The PC parts
need the agent running; the clock, weather, notes and timers belong to the phone itself.

### Home: your own desk panel

Widgets and buttons on a grid that you arrange yourself (see [Arranging Home](#arranging-home)).

| Widget | What it shows or does |
|---|---|
| Clock | Time, date and the weather now, the PC's name and whether it is connected by Wi-Fi or USB |
| Analog clock | A clock with hands, with the date when it is large enough |
| Media | What is playing on the PC with its cover or app icon, a bar you can drag to seek, play / pause, previous, next and the volume |
| Claude Code | What Claude is working on right now and whether it is working or waiting for you |
| Brightness | One brightness slider for each monitor of the PC, lying or upright (the ↕ button on the widget while arranging) |
| Camera | A picture from your Home Assistant camera, refreshed every few moments; tap it for full screen and live video |
| PC | Processor, graphics temperature, memory and network in one small tile |
| Shortcuts | Several Deck buttons together |
| Forecast | The weather ahead |
| Notifications | The latest notifications from the PC |
| Notes | A note saved on the phone |
| Home server | State of your CasaOS server |
| Timer, Pomodoro | A countdown and a focus / break timer |

Any single Deck button can be placed too. Ready-made layouts: **PhoneBox**, **Coding**, **Media**, **Monitor** and **Calm**.

### Overview: how the PC is doing

Processor load with every thread, memory and swap, CPU / graphics / board temperatures and fans, network speed up and
down, every drive's used space, battery and uptime. A switch at the top changes to the home server and back.

### Deck: a button panel for the PC

Hold a button (or tap the gear) to make the Deck your own: drag to move, drag the round handle to resize, ✕ to remove and
**+ Button** to put it back, tap a button to give it a colour or move it to another page. Sideways and upright each keep
their own arrangement; **Reset deck** restores the original.

* Open the browser, terminal, files or code editor, show the desktop, copy and paste.
* Play / pause, previous, next, quieter, louder, mute, and microphone on / off.
* **App volumes**: a separate volume for each program that is using sound.
* Lock, sleep, restart and shut down. Restart and shut down need two taps.
* Your own buttons from `deck.json` on the PC: start a program, open a web page or send a key combination.

### Claude: follow Claude Code

The **Claude Code** widget on Home shows the session that needs you or is working: its project, what you asked, what it
is doing now and the steps before. The phone vibrates when Claude finishes or waits for you. When Claude asks for
permission, a full screen appears over any tab with the tool, the project, the exact command and the time left, and you
choose **Allow once**, **Deny** or **Answer on the PC**. The app comes to the front if it is allowed to keep running
(see [Keep it on screen](#5-keep-it-on-screen)).

Questions and plan approvals can only be answered on the PC. For those the phone vibrates and shows that Claude is
waiting on the PC, until you answer there or tap **OK**.

### More

* **Today & weather**: current weather, rain chance, humidity, wind, UV, sunrise and sunset, the next 24 hours and the
  next days, plus the Pomodoro, timer and notes.
* **PC notifications**: what arrived on the PC, with a button to clear the list on the phone.
* **App volumes** and **Home server**.
* **Busiest programs**: sorted by processor or memory, with **End** to close one (two taps).
* **Alerts**: what is wrong right now and a history of what was.
* **Settings**: theme, hiding the phone's top bar, sounds, camera, night clock, pairing, home server login, refresh speed, vibration, keep screen on and alert limits.

### While it sits on your desk

* A dim **night clock** during the hours you set, or while the PC is locked.
* A banner and vibration when the processor, memory, temperature, disk or battery passes your limit, the PC stops
  answering or a fan stops.
* It runs full screen, hiding the phone's top bar. A swipe down from the top edge still opens the phone's menus;
  switch this off in **Settings** > **Look**.
* It can keep the screen on, and it uses the USB cable instead of Wi-Fi by itself when one is connected.

### Arranging Home

Hold a widget, or tap the gear.

* **Move:** drag the widget. **Resize:** drag the round handle in its corner. **Remove:** tap ✕.
* **+ Widget** adds a widget, **+ Button** adds a single Deck button, **Presets** applies a ready-made layout.
* Tap **Done**. Sideways and upright each keep their own arrangement.

### Good to know

* Restart, shut down and ending a program take two taps.
* Clearing notifications only hides them on the phone.
* Set your city on the weather page (tap the weather on Home).
* Deck buttons in `deck.json` can be of type `app`, `url`, `keys`, `lock` or `sleep`. The phone only sends the button's
  id; what it runs is defined on the PC. On Linux, `keys` needs `ydotool` (Wayland) or `xdotool` (X11), and app
  volumes need `pactl`.
* Brightness: on Windows, external monitors need DDC/CI switched on in the monitor's own menu (some turn it off in HDR
  mode). On Linux, the laptop screen works as it is; external monitors need `ddcutil` with access to `/dev/i2c-*`.
* Alerts (CPU, memory, temperature, disk, battery, PC not answering, stopped fan) show as a banner and vibration while
  the app is open. Set the limits in Settings.

## Setup

You need the agent on the PC and the app on the phone, both from the
[releases page](https://github.com/Glmmd/pcwatch/releases/latest). Phone and PC must be on the same network,
or connected by USB cable.

### 1. PC: Windows

1. Download `pcwatch-agent-windows-amd64.exe` and put it in a folder where it can stay.
2. Run it. It is not code-signed, so SmartScreen may warn: *More info > Run anyway*.
3. Say yes if it asks to start with Windows. A PC Watch icon appears in the system tray and a page with a QR code
   opens in your browser.
4. When Windows Firewall asks, allow **Private networks only**.

### 1. PC: Linux

```sh
chmod +x pcwatch-agent-linux-amd64
./pcwatch-agent-linux-amd64 -install
```

This copies it to `~/.local/bin/pcwatch-agent`, adds it to the app menu and starts it at login (no root needed).
Then launch **PC Watch agent**; the QR page opens. The tray icon works on KDE, XFCE and other desktops with a
StatusNotifier tray (GNOME needs the AppIndicator extension). If your firewall blocks it, open TCP port 8765 for your
local network. Use `-arm64` instead on ARM computers. Linux support for controls and notifications has not been
tested on a real desktop yet.

### 2. Phone

Copy `pcwatch.mojito_<version>_all.click` to the phone (for example into Downloads) and install it from the Terminal app:

```sh
pkcon install-local --allow-untrusted ~/Downloads/pcwatch.mojito_*_all.click
```

### 3. Pair

Open **PC Watch**. It starts the camera scanner: point it at the QR code on the PC. That is all.

* Show the code again: tray icon > **Pair a phone**, or run the agent with `-qr`.
* Camera not usable: copy the pairing link from that page into *Settings > Quick pairing*, or type the PC's address
  and token by hand under *Your computer* (monitoring only; controls need the QR code or link).
* **USB cable:** nothing to set up. The app switches to the cable by itself when it can reach the PC over it.

### 4. Optional features (switch them on in the PC's tray menu)

| Tray option | What it does |
|---|---|
| **Claude Code panel** | Shows Claude Code sessions on the phone. Adds hooks and a status line to `~/.claude/settings.json` (backup: `settings.json.pcwatch-backup`). Restart your Claude Code sessions afterwards. |
| **Answer Claude prompts from phone** | Lets you Allow or Deny permission requests on the phone. A request waits 45 s for the phone, then the PC asks as usual. |
| **Show PC notifications on phone** | Sends the PC's notifications to the paired phone. Private content, so it is off by default. |
| **Edit phone shortcuts** | Opens `deck.json`, the list of your own Deck buttons. |

### 5. Keep it on screen

Turn on *Settings > Night clock* for a dim clock at night or while the PC is locked. Ubuntu Touch pauses apps in the
background; to keep PC Watch running (so a Claude request can bring it to the front), run once on the phone:

```sh
gsettings set com.canonical.qtmir lifecycle-exempt-appids "['pcwatch.mojito']"
```

This replaces the current list. Check it first with `gsettings get com.canonical.qtmir lifecycle-exempt-appids` and
keep any entries already there. It uses more battery, so keep the phone plugged in.

### 6. Door camera (Home Assistant)

This is optional and needs no agent on the PC: the phone talks to Home Assistant itself.

1. In Home Assistant open your profile > **Security** > **Long-lived access tokens** > **Create token**. Keep the
   window with its QR code open.
2. On the phone open *Settings > Camera (Home Assistant)*, enter the address (for example `192.168.1.10:8123`) and
   tap **Scan token QR**.
3. Tap **Find cameras**, then choose the camera and, for alerts, the motion sensor.
4. On Home add the **Camera** widget with **+ Widget**.

* The small widget shows still pictures. Full screen shows live video over WebRTC, which needs Home Assistant's go2rtc
  and a camera stream in **H.264** (H.265 does not play on the phone; many cameras have an H.264 substream).
* The motion alert works while the app is on screen. Switch the alert, its sound and its vibration separately in Settings.
* The token gives full access to your Home Assistant. It is stored on the phone (plain text in the app's settings
  file) and sent over your network as your Home Assistant address allows (plain HTTP by default).

## If something does not work

| Problem | Try |
|---|---|
| Phone says the PC is offline | Same Wi-Fi? Firewall allowed for private networks? Agent running (tray icon)? Open *Settings > Test connection*. |
| Monitoring works, buttons do not | Pair again by QR code or pairing link. |
| Live video says "stream source is not supported by go2rtc" after Home Assistant restarts | Reload the **go2rtc** integration once Home Assistant has started (an automation with the `homeassistant.reload_config_entry` action does it for you). Seen on Home Assistant 2026.5 with a generic camera. |
| Claude widget says to turn on the panel | Tick **Claude Code panel** and restart the Claude Code sessions. |
| No notifications | Tick **Show PC notifications on phone**; on Windows allow notification access if asked. |
| Fans or CPU temperature missing on Windows | See *Temperatures and fans* below. |

Agent options: `-show` (connection details), `-qr`, `-new-token`, `-install`, `-uninstall`,
`-claude on|off`, `-claude-approve on|off`, `-notifications on|off`.

**Security:** monitoring pages use the pairing token over plain HTTP, so use it only on a network you trust. Controls,
notifications and the Claude panel go through an encrypted, authenticated channel (ChaCha20 + HMAC-SHA256,
replay-protected) with a 256-bit key that only travels inside the pairing QR code or link. The pairing page is served to
the PC itself only.

## Building

* Agent: `scripts/build-agent.sh` (Go; see `agent/go.mod` for the version). Output goes to `dist/`.
* App: `PHONE=phablet@<phone-ip> PORT=8022 scripts/deploy-to-phone.sh` copies the app to the phone, runs
  `click build` there and installs it.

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
