import QtQuick 2.12
import Qt.labs.settings 1.0
import "."

// All state and logic: polling the PC agent, history, alert rules, notifications.
Item {
    id: mon

    readonly property alias cfg: st
    Settings {
        id: st
        category: "pcwatch"
        property string host: ""
        property int port: 8765
        property string token: ""
        property string key: ""         // 256-bit key from the QR code, for controls and the Claude panel
        property string city: ""        // weather
        property real lat: 0
        property real lon: 0
        property string notes: ""
        property int uiRev: 0
        property string name: ""        // PC name, remembered from pairing
        property string alt: ""         // every address from the pairing code, best first
        property string casaHost: ""    // home server (CasaOS) address, e.g. 192.168.1.30
        property string casaUser: ""
        property string casaPass: ""
        property string style: "panel"  // panel | cyber | glossy | glass | flat
        property int interval: 2
        property bool alertsOn: true
        property bool popups: true
        property bool vibrate: true
        property bool keepOn: false
        property string haHost: ""     // Home Assistant, for the camera and its motion sensor
        property string haToken: ""
        property string haCamera: ""
        property string haMotion: ""
        property bool haLive: true         // live video in full screen
        property bool haLiveTrying: false  // set while the web engine starts, to notice a crash
        property bool motionAlert: true
        property bool motionSound: true
        property bool motionVibrate: true
        property bool sounds: true
        property bool tapSounds: true
        property bool fullScreen: true   // hide the phone's top bar
        property bool screensVertical: false   // Brightness widget: upright sliders
        property string layoutL: ""    // Home widgets and their places, sideways
        property string layoutP: ""    // and upright

        property string deckL: ""      // Deck keys: page, place and size, sideways
        property string deckP: ""      // and upright
        property string deckHidden: "" // keys taken off the Deck
        property string deckColors: "" // keys given another colour
        property int notesCleared: 0   // notifications up to this time are hidden
        property string notesGone: ""  // and these single ones
        property bool night: true       // dim clock between these hours
        property int nightFrom: 23
        property int nightTo: 7
        property bool nightLocked: true // and while the PC is locked
        property string home: ""       // Home widgets, comma separated ("" = the default preset)
        property string usbHost: ""    // the PC's address on the USB cable, while it works
        property string addrs: ""      // every address the PC reported
        property int cpuLimit: 90
        property int memLimit: 90
        property int tempLimit: 85
        property int diskLimit: 92
        property int batLimit: 15
    }

    Binding { target: Skin; property: "style"; value: st.style }

    // ---- live state ----
    property var status: null
    // The cable wins over Wi-Fi: Link.qml sets usbHost once the PC answers there.
    readonly property string host: st.usbHost !== "" ? st.usbHost : st.host
    readonly property bool usb: host.indexOf("10.15.19.") === 0
    property bool keepAwake: false     // Claude is working or asking: don't let the screen switch off
    onKeepAwakeChanged: applyKeepOn()
    property bool nightAwake: false    // the night clock is showing
    property bool alertAwake: false    // motion alert or full-screen camera
    onAlertAwakeChanged: applyKeepOn()
    onNightAwakeChanged: applyKeepOn()
    property bool online: false
    property bool everOnline: false
    property int failures: 0
    property string error: ""
    property real lastOk: 0
    property var hist: ({ cpu: [], mem: [], rx: [], tx: [] })
    property int histTick: 0
    property var procs: []
    property string procSort: "cpu"
    property bool procsWanted: false
    property var activeAlerts: ({})
    property int activeCount: 0
    property alias log: logModel
    property string banner: ""
    readonly property bool configured: st.host !== "" && st.token !== ""
    readonly property bool appActive: Qt.application.state === Qt.ApplicationActive
    property bool busy: false
    property bool pbusy: false
    property var streak: ({})

    signal alertRaised(string title, string text)

    ListModel { id: logModel }

    // ---- optional native bits, created dynamically so a missing module can't break the app ----
    property var tray: null
    property var buzz: null
    property var screenSaver: null
    Component.onCompleted: {
        if (st.uiRev < 1) { st.style = "panel"; st.uiRev = 1 }   // the new look; the old ones stay in Settings
        // NOTE: a Qt.labs.platform SystemTrayIcon was tried for system notifications; it was
        // followed by a Lomiri shell crash when the app closed, so it is deliberately not used.
        try {
            buzz = Qt.createQmlObject('import QtQuick 2.12; import QtFeedback 5.0; HapticsEffect { attackIntensity: 0.0; attackTime: 50; intensity: 1.0; duration: 350; fadeTime: 50; fadeIntensity: 0.0 }', mon, "buzz")
        } catch (e) { console.log("pcwatch: no haptics: " + e) }
        applyKeepOn()
    }
    // Only touch the screensaver API when the user turns "keep screen on" on (created lazily).
    function applyKeepOn() {
        if (!screenSaver && (st.keepOn || keepAwake || nightAwake || alertAwake)) {
            try {
                screenSaver = Qt.createQmlObject('import QtQuick 2.12; import QtSystemInfo 5.0; ScreenSaver { screenSaverEnabled: true }', mon, "ss")
            } catch (e) { console.log("pcwatch: no screensaver control: " + e) }
        }
        if (screenSaver) screenSaver.screenSaverEnabled = !(st.keepOn || keepAwake || nightAwake || alertAwake)
    }
    Connections { target: st; onKeepOnChanged: mon.applyKeepOn() }

    // ---- http ----
    function url(path) {
        return "http://" + host + ":" + st.port + path + (path.indexOf("?") < 0 ? "?" : "&") + "t=" + encodeURIComponent(st.token)
    }
    function get(path, ok, fail) {
        var x = new XMLHttpRequest()
        var finished = false
        function finish(status, text) {
            if (finished) return
            finished = true
            if (status === 200) {
                var o
                try { o = JSON.parse(text) } catch (e) { fail("Bad reply from PC"); return }
                ok(o)
            } else if (status === 401) fail("Wrong token")
            else if (status === 429) fail("Too many wrong tokens - restart the agent")
            else if (status === 0) fail("Can't reach the PC")
            else fail("HTTP " + status)
        }
        x.onreadystatechange = function () { if (x.readyState === 4) finish(x.status, x.responseText) }
        x.open("GET", url(path))
        x.send()
        dog.watch(x, 4000, function () { finish(0, ""); x.abort() })
    }

    Watchdog { id: dog }

    function push(arr, v) { arr.push(v); if (arr.length > 90) arr.shift() }

    function poll() {
        if (!configured || busy) return
        busy = true
        get("/api/status", function (s) {
            busy = false
            failures = 0; online = true; everOnline = true; error = ""; lastOk = Date.now()
            status = s
            push(hist.cpu, s.cpu); push(hist.mem, s.memPct); push(hist.rx, s.netRx); push(hist.tx, s.netTx)
            histTick++
            evaluate(s)
        }, function (msg) {
            busy = false
            failures++; error = msg
            if (st.usbHost !== "") st.usbHost = ""     // cable pulled: back to Wi-Fi
            if (failures >= 2) online = false
            if (failures >= 2 && failures % 4 === 2) rediscover()
            if (failures === 3 && everOnline) raise("offline", "bad", "PC unreachable", msg + " (" + host + ")")
        })
    }
    function pollProcs() {
        if (!configured || !procsWanted || pbusy) return
        pbusy = true
        get("/api/procs?n=12&sort=" + procSort, function (o) {
            pbusy = false
            if (o.sort === procSort) procs = o.procs
        }, function () { pbusy = false })
    }
    onProcSortChanged: { procs = []; pollProcs() }
    onProcsWantedChanged: if (procsWanted) pollProcs()

    Timer {
        interval: Math.max(1, st.interval) * 1000
        repeat: true; triggeredOnStart: true
        running: mon.configured && mon.appActive
        onTriggered: { mon.poll(); mon.pollProcs() }
    }

    // ---- pairing via QR / pasted link: pcwatch://pair?h=ip1,ip2&p=8765&t=TOKEN&n=name ----
    function parsePairLink(text) {
        var pre = "pcwatch://pair?"
        if (typeof text !== "string" || text.indexOf(pre) !== 0) return null
        var o = {}, parts = text.substring(pre.length).split("&")
        for (var i = 0; i < parts.length; i++) {
            var kv = parts[i].split("=")
            if (kv.length === 2) {
                try { o[kv[0]] = decodeURIComponent(kv[1].replace(/\+/g, " ")) } catch (e) { return null }
            }
        }
        var port = parseInt(o.p)
        if (!o.h || !o.t || !(port > 0 && port < 65536)) return null
        return { hosts: o.h.split(",").filter(function (h) { return /^[0-9a-zA-Z.\-]+$/.test(h) }), port: port, token: o.t, key: /^[0-9a-f]{64}$/.test(o.k || "") ? o.k : "", name: o.n || "" }
    }
    // Asks every address at once but prefers earlier ones in the list (Wi-Fi/LAN addresses come first,
    // a USB-cable address can answer fastest yet vanish when unplugged). Calls cb(host or "").
    function chooseHost(hosts, port, token, cb) {
        var n = hosts.length, res = new Array(n), done = false
        function decide() {
            if (done) return
            for (var j = 0; j < n; j++) {
                if (res[j] === undefined) return          // still waiting on a better-ranked address
                if (res[j] === true) { done = true; cb(hosts[j]); return }
            }
            done = true; cb("")
        }
        hosts.forEach(function (h, i) {
            var x = new XMLHttpRequest()
            x.timeout = 3500
            x.onreadystatechange = function () {
                if (x.readyState !== 4) return
                res[i] = (x.status === 200)
                decide()
            }
            x.open("GET", "http://" + h + ":" + port + "/api/status?t=" + encodeURIComponent(token))
            x.send()
            dog.watch(x, 3500, function () { res[i] = false; decide(); x.abort() })
        })
        if (n === 0) cb("")
    }

    // Saves the PC (name, token, every address) and connects to the best reachable address.
    function applyPairLink(text, done) {
        var p = parsePairLink(text)
        if (!p || p.hosts.length === 0) { done(false, "That is not a PC Watch code"); return }
        st.port = p.port
        st.token = p.token
        st.key = p.key
        st.name = p.name
        st.usbHost = ""
        st.addrs = p.hosts.join(",")
        st.alt = p.hosts.join(",")
        chooseHost(p.hosts, p.port, p.token, function (h) {
            if (h !== "") {
                st.host = h
                failures = 0; error = ""
                poll()
                done(true, "Connected to " + (p.name || h))
            } else {
                st.host = p.hosts[0]
                done(false, "Got the code but can't reach the PC. Is the phone on the same Wi-Fi as the PC?")
            }
        })
    }

    // The PC's address changed (new DHCP lease, cable unplugged...): try every remembered address again.
    property bool rediscovering: false
    function rediscover() {
        if (rediscovering || st.alt === "") return
        rediscovering = true
        chooseHost(st.alt.split(","), st.port, st.token, function (h) {
            rediscovering = false
            if (h !== "") {
                if (h !== st.host) st.host = h
                failures = 0
                poll()
            }
        })
    }

    // test button in settings
    function test(done) {
        get("/api/status", function (s) { done(true, "Connected to " + s.host + " (" + s.os + ")") }, function (m) { done(false, m) })
    }

    // ---- alerts ----
    function stamp() { return Qt.formatTime(new Date(), "HH:mm:ss") }
    function raise(key, level, title, text) {
        if (activeAlerts[key]) return
        activeAlerts[key] = { level: level, title: title, text: text, since: stamp() }
        activeCount = Object.keys(activeAlerts).length
        activeAlertsChanged()
        logModel.insert(0, { time: stamp(), level: level, title: title, text: text })
        if (logModel.count > 60) logModel.remove(60)
        if (st.alertsOn) notify(title, text)
    }
    function clear(key) {
        var a = activeAlerts[key]
        if (!a) return
        delete activeAlerts[key]
        activeCount = Object.keys(activeAlerts).length
        activeAlertsChanged()
        streak[key] = 0
        logModel.insert(0, { time: stamp(), level: "ok", title: "Back to normal", text: a.title })
        if (logModel.count > 60) logModel.remove(60)
    }
    // condition must hold for 3 samples in a row before alerting; clears once clearly below the limit
    function rule(key, level, title, text, over, clearly) {
        if (over) {
            streak[key] = (streak[key] || 0) + 1
            if (streak[key] >= 3) raise(key, level, title, text)
        } else {
            streak[key] = 0
            if (clearly) clear(key)
        }
    }
    function evaluate(s) {
        if (activeAlerts["offline"]) clear("offline")
        rule("cpu", "warn", "CPU busy", "CPU at " + Math.round(s.cpu) + "%", s.cpu >= st.cpuLimit, s.cpu < st.cpuLimit - 8)
        rule("mem", "warn", "Memory high", "RAM at " + Math.round(s.memPct) + "%", s.memPct >= st.memLimit, s.memPct < st.memLimit - 4)
        var hot = null, maxT = 0
        for (var i = 0; i < s.temps.length; i++)
            if (s.temps[i].c > maxT) { maxT = s.temps[i].c; hot = s.temps[i] }
        rule("temp", "bad", "PC running hot", hot ? hot.name + " " + Math.round(hot.c) + "°C" : "", maxT >= st.tempLimit, maxT < st.tempLimit - 5)
        var worst = null
        for (var d = 0; d < s.disks.length; d++)
            if (!worst || s.disks[d].percent > worst.percent) worst = s.disks[d]
        rule("disk", "warn", "Disk almost full", worst ? worst.mount + " at " + Math.round(worst.percent) + "%" : "", worst && worst.percent >= st.diskLimit, !worst || worst.percent < st.diskLimit - 2)
        var stopped = null
        for (var f = 0; f < s.fans.length; f++)
            if (s.fans[f].rpm === 0 && maxT >= 75) stopped = s.fans[f]   // laptop fans often rest below ~70 °C
        rule("fan", "bad", "Fan stopped", stopped ? stopped.name + " reads 0 RPM while the PC is hot" : "", stopped !== null, stopped === null)
        rule("battery", "warn", "PC battery low", s.battery + "%", s.battery >= 0 && s.battery <= st.batLimit && !s.charging, s.battery < 0 || s.charging || s.battery > st.batLimit + 5)
    }
    function notify(title, text) {
        alertRaised(title, text)
        banner = title + " - " + text
        Sfx.play("warn")
        bannerTimer.restart()
        if (st.popups && tray) { try { tray.showMessage(title, text, 2, 8000) } catch (e) {} }
        if (st.vibrate && buzz) { try { buzz.start() } catch (e) {} }
    }
    Timer { id: bannerTimer; interval: 7000; onTriggered: mon.banner = "" }
    function clearLog() { logModel.clear() }

    // ---- formatting helpers ----
    function bytes(n) {
        var u = ["B", "KB", "MB", "GB", "TB"], i = 0
        while (n >= 1024 && i < 4) { n /= 1024; i++ }
        return (i >= 3 ? n.toFixed(1) : Math.round(n)) + " " + u[i]
    }
    function rate(n) { return bytes(n) + "/s" }
    function uptime(sec) {
        var d = Math.floor(sec / 86400), h = Math.floor(sec % 86400 / 3600), m = Math.floor(sec % 3600 / 60)
        return d > 0 ? d + "d " + h + "h" : h + "h " + m + "m"
    }
    function levelColor(p, warn, bad) { return p >= bad ? "#f87171" : p >= warn ? "#fbbf24" : "#4ade80" }
}
