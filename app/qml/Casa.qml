import QtQuick 2.12
import "."

// Home server (CasaOS) client: login, polling, history and alerts.
// CasaOS API (0.4.x): POST /v1/users/login -> access token (about 3 h), then GET with "Authorization: <token>".
Item {
    id: casa
    property var mon
    readonly property var cfg: mon.cfg
    readonly property bool configured: cfg.casaHost !== "" && cfg.casaUser !== "" && cfg.casaPass !== ""
    property bool active: false          // server tab is showing: poll faster

    // ---- live state ----
    property var util: null
    property var apps: []
    property var volumes: []             // system disk + every mounted storage drive
    property string version: ""
    property string model: ""
    property bool online: false
    property bool everOnline: false
    property int failures: 0
    property string error: ""
    property real netRx: 0
    property real netTx: 0
    property var hist: ({ cpu: [], mem: [], rx: [] })
    property int histTick: 0
    readonly property int appsRunning: { var n = 0; for (var i = 0; i < apps.length; i++) if (apps[i].running) n++; return n }

    property string token: ""
    property bool busy: false
    property bool slowBusy: false
    property int tickN: 0
    property real lastRx: -1
    property real lastTx: -1
    property real lastT: 0
    property var sysDisk: null
    property var storage: []

    function baseUrl() { return "http://" + cfg.casaHost.trim().replace(/^https?:\/\//i, "").replace(/\/+$/, "") }

    // one HTTP call; fail(message, httpStatus)
    function raw(method, path, body, auth, ok, fail) {
        var x = new XMLHttpRequest()
        x.timeout = 6000
        x.onreadystatechange = function () {
            if (x.readyState !== 4) return
            if (x.status === 200) {
                var o
                try { o = JSON.parse(x.responseText) } catch (e) { fail("Bad reply from the server", 200); return }
                ok(o)
            } else if (x.status === 401) fail("Login expired", 401)
            else if (x.status === 0) fail("Can't reach the server", 0)
            else fail("HTTP " + x.status, x.status)
        }
        x.open(method, baseUrl() + path)
        if (body) x.setRequestHeader("Content-Type", "application/json")
        if (auth) x.setRequestHeader("Authorization", token)
        x.send(body ? JSON.stringify(body) : undefined)
    }

    // ---- login (one at a time; everyone waiting gets the result) ----
    property bool logging: false
    property var loginQ: []
    function ensureToken(ok, fail) {
        if (token !== "") { ok(); return }
        loginQ.push({ ok: ok, fail: fail })
        if (logging) return
        logging = true
        function finish(good, msg) {
            logging = false
            var q = loginQ; loginQ = []
            for (var i = 0; i < q.length; i++) good ? q[i].ok() : q[i].fail(msg)
        }
        raw("POST", "/v1/users/login", { username: cfg.casaUser, password: cfg.casaPass }, false, function (o) {
            var t = o && o.data && o.data.token ? o.data.token.access_token : ""
            if (t) { token = t; finish(true, "") }
            else finish(false, "Wrong username or password")
        }, function (m, status) {
            finish(false, status >= 400 && status < 500 ? "Wrong username or password" : m)
        })
    }

    // authorised GET; logs in again once if the token was rejected
    function api(path, ok, fail, retried) {
        ensureToken(function () {
            raw("GET", path, null, true, ok, function (m, status) {
                if (status === 401 && !retried) { token = ""; api(path, ok, fail, true) }
                else fail(m)
            })
        }, fail)
    }

    function reset() {
        token = ""; util = null; apps = []; volumes = []; storage = []; sysDisk = null
        version = ""; model = ""; online = false; everOnline = false; failures = 0; error = ""
        lastRx = -1; lastTx = -1; netRx = 0; netTx = 0
        hist = { cpu: [], mem: [], rx: [] }; histTick++
        busy = false; slowBusy = false; tickN = 0
        mon.clear("casa-offline")
        if (configured) poll()
    }
    Connections {
        target: cfg
        onCasaHostChanged: casa.reset()
        onCasaUserChanged: casa.reset()
        onCasaPassChanged: casa.reset()
    }

    function push(arr, v) { arr.push(v); if (arr.length > 90) arr.shift() }

    function poll() {
        if (!configured || busy) return
        busy = true
        api("/v1/sys/utilization", function (o) {
            busy = false
            var u = o.data
            failures = 0; online = true; everOnline = true; error = ""
            if (mon.activeAlerts["casa-offline"]) mon.clear("casa-offline")
            util = u
            sysDisk = u.sys_disk || null
            // network speed from the byte counters of every interface that is up
            var rx = 0, tx = 0, now = Date.now()
            for (var i = 0; i < (u.net || []).length; i++)
                if (u.net[i].state === "up") { rx += u.net[i].bytesRecv; tx += u.net[i].bytesSent }
            if (lastRx >= 0 && now > lastT && rx >= lastRx && tx >= lastTx) {
                netRx = (rx - lastRx) * 1000 / (now - lastT)
                netTx = (tx - lastTx) * 1000 / (now - lastT)
            }
            lastRx = rx; lastTx = tx; lastT = now
            push(hist.cpu, u.cpu.percent); push(hist.mem, u.mem.usedPercent); push(hist.rx, netRx)
            histTick++
            rebuildVolumes()
            evaluate(u)
        }, function (m) {
            busy = false
            failures++; error = m
            if (failures >= 2) online = false
            if (failures === 3 && everOnline) mon.raise("casa-offline", "bad", "Home server unreachable", m + " (" + cfg.casaHost + ")")
        })
        // storage, apps and version change slowly: every third round
        if (tickN++ % 3 === 0) pollSlow()
    }

    function pollSlow() {
        if (slowBusy) return
        slowBusy = true
        var left = 2
        function done() { if (--left === 0) slowBusy = false }
        api("/v1/storage", function (o) {
            storage = o.data || []
            rebuildVolumes(); done()
        }, function () { done() })
        api("/v2/app_management/web/appgrid", function (o) {
            var list = []
            var d = o.data || []
            for (var i = 0; i < d.length; i++) {
                var a = d[i], t = a.title || {}
                list.push({ name: t.custom || t.en_US || a.name, status: a.status || "", running: a.status === "running" })
            }
            list.sort(function (p, q) { return p.name.toLowerCase() < q.name.toLowerCase() ? -1 : 1 })
            apps = list; done()
        }, function () { done() })
        if (version === "") api("/v1/sys/version", function (o) { version = o.data.current_version || "" }, function () {})
        if (model === "") api("/v1/sys/hardware", function (o) { model = (o.data.drive_model || "").replace(/\u0000/g, "").trim() }, function () {})
    }

    function rebuildVolumes() {
        var v = []
        if (sysDisk && sysDisk.size > 0) v.push({ name: "System", size: sysDisk.size, used: sysDisk.used })
        for (var i = 0; i < storage.length; i++) {
            var d = storage[i], ch = d.children || []
            for (var j = 0; j < ch.length; j++) {
                var size = parseFloat(ch[j].size), used = parseFloat(ch[j].used)
                if (size > 0) v.push({ name: d.disk_name + (ch.length > 1 ? " " + ch[j].drive_name : ""), size: size, used: used })
            }
        }
        volumes = v
    }

    function evaluate(u) {
        var t = u.cpu.temperature
        mon.rule("casa-temp", "bad", "Home server running hot", "Server at " + Math.round(t) + "°C", t >= cfg.tempLimit, t < cfg.tempLimit - 5)
        mon.rule("casa-mem", "warn", "Server memory high", "Server RAM at " + Math.round(u.mem.usedPercent) + "%", u.mem.usedPercent >= cfg.memLimit, u.mem.usedPercent < cfg.memLimit - 4)
        var worst = null, wp = 0
        for (var i = 0; i < volumes.length; i++) {
            var p = volumes[i].used * 100 / volumes[i].size
            if (p > wp) { wp = p; worst = volumes[i] }
        }
        mon.rule("casa-disk", "warn", "Server disk almost full", worst ? worst.name + " at " + Math.round(wp) + "%" : "", worst !== null && wp >= cfg.diskLimit, wp < cfg.diskLimit - 2)
    }

    // test button in settings: always logs in fresh
    function test(done) {
        token = ""
        api("/v1/sys/version", function (o) {
            version = o.data.current_version || version
            done(true, "Connected to CasaOS " + version)
            poll()
        }, function (m) { done(false, m) })
    }

    Timer {
        interval: casa.active ? 5000 : 20000
        repeat: true; triggeredOnStart: true
        running: casa.configured && mon.appActive
        onTriggered: casa.poll()
    }
}
