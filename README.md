# PC Watch

Monitor your computer from your phone over the local network (Wi-Fi/LAN, no cable): CPU and per-thread load,
RAM, storage, network speed, temperatures, fans, PC battery and the busiest programs, with alerts.

* `agent/` - **pcwatch-agent**, a ~7 MB single-file program for the PC (Windows and Linux, written in Go).
* `app/` - **PC Watch**, a native QML app for **Ubuntu Touch 24.04** (`.click`, architecture `all`).

Four visual styles (Cyber is the default): **Cyber** (AMOLED black, monospaced, neon cyan/amber/green), Glossy
(metallic gradient buttons), Glass, Flat. The Overview page always fits the screen, in portrait and landscape.

## PC side

1. Build or download the agent (`scripts/build-agent.sh`, or the release binaries) and run it on the PC.
   It prints the PC's addresses, the port (8765) and a 10-character pairing token, and opens a **QR code page**.
2. **Windows:** the agent lives in the system tray (no window). On first run it asks whether it should start with
   Windows; you can change that any time from its tray icon (**Start with Windows**), together with **Pair a phone
   (show QR code)** and **Quit**. It uses the per-user `Run` registry key, so no administrator rights are needed.
   Allow the firewall prompt for **Private networks only**. (`pcwatch-agent -install` / `-uninstall` do the same from a terminal.)
   **Linux:** `./pcwatch-agent -install` creates a systemd user service, `-uninstall` removes it.
3. `pcwatch-agent -show` prints the details again, `-qr` reopens the pairing page, `-new-token` rotates the token.

Cost to the PC: about 10-25 MB of RAM, lowest CPU priority, and **no work at all** while the phone is not asking
(every sample is taken on demand). The process list is only read while the Programs tab is open.

### Temperatures and fans

* Linux: read from `/sys/class/hwmon`, plus `nvidia-smi` for NVIDIA GPUs. Nothing to install.
* Windows without extra software: NVIDIA GPU temperature (`nvidia-smi`) and the ACPI thermal zone.
* Windows CPU core temperatures and fan RPM need [LibreHardwareMonitor](https://github.com/LibreHardwareMonitor/LibreHardwareMonitor)
  (it loads a driver, so run it as administrator) with *Options > Remote Web Server > Run* (port 8085).
  The agent switches to it automatically.

### Security

Read-only; every request needs the token; an address is locked out after 10 wrong tries. The QR/pairing page contains the
token, so it is served to the PC itself only (requests from the network get 404). It speaks plain HTTP: use it on a
network you trust.

## Phone side

Install the `.click` (`scripts/deploy-to-phone.sh`, or `click install --allow-unauthenticated`) and open **PC Watch**.
On first launch it opens the QR scanner: point it at the code the agent shows. The app remembers the PC (name and every
address in the code), prefers the Wi-Fi/LAN address over a USB-cable one, and re-tries the remembered addresses by itself
if the PC's address changes. Fallbacks: paste the pairing link (Settings > Quick pairing) or type address + token.

Alerts (CPU, memory, temperature, disk, PC battery, PC stopped answering, fan at 0 RPM while warm) need to hold for
3 refreshes in a row, and show as an in-app banner plus vibration while the app is open. System notifications are not
used: a tray-icon notification attempt crashed the Lomiri shell when the app closed.

The app only polls while it is on screen (Lomiri suspends background apps), which keeps the PC idle.

## Building

* Agent: `scripts/build-agent.sh` (Go 1.23+; `go.mod` pins what the dependencies need).
* App: `PHONE=phablet@<phone-ip> PORT=8022 scripts/deploy-to-phone.sh` copies the app to the phone, runs `click build`
  there and installs it.

## Third-party code

* [jsQR](https://github.com/cozmo/jsQR) 1.4.0 (Apache-2.0, `app/qml/jsQR.LICENSE`): QR decoding in the scanner.
* [gopsutil](https://github.com/shirou/gopsutil) (BSD-3-Clause) and [go-qrcode](https://github.com/skip2/go-qrcode) (MIT) in the agent.

## License

MIT (see `LICENSE`).
