import QtQuick 2.12
import "."

// Home Assistant: the camera's picture and the motion sensor, over its REST API with a long-lived token.
Item {
    id: ha
    property var mon
    readonly property var cfg: mon.cfg
    readonly property bool configured: cfg.haHost !== "" && cfg.haToken !== ""
    property bool denied: false      // the token was refused: stop asking, or HA may ban the phone
    property string problem: ""
    property var cameras: []         // [{ id, name }]
    property var sensors: []
    property string camToken: ""     // short-lived key for the picture, renewed every minute
    property int viewers: 0          // camera pictures on screen
    property bool moving: false
    property string sensorName: ""
    property string seenState: ""
    property string seenChange: ""
    property bool polling: false
    property real lastAlert: 0
    signal motion()

    function baseUrl() {
        var h = cfg.haHost.trim().replace(/\/+$/, "")
        if (/^https?:\/\//i.test(h)) return h
        return "http://" + h + (/:\d+$/.test(h) ? "" : ":8123")
    }
    function get(path, ok, fail) {
        var x = new XMLHttpRequest()
        x.timeout = 6000
        x.onreadystatechange = function () {
            if (x.readyState !== 4) return
            var o = null
            if (x.status === 200) { try { o = JSON.parse(x.responseText) } catch (e) {} }
            if (o !== null) { problem = ""; ok(o); return }
            if (x.status === 401 || x.status === 403) denied = true
            problem = denied ? "Home Assistant refused the token"
                    : x.status === 0 ? "Can't reach Home Assistant"
                    : x.status === 404 ? "Home Assistant doesn't know that entity" : "Home Assistant answered " + x.status
            if (fail) fail()
        }
        x.open("GET", baseUrl() + path)
        x.setRequestHeader("Authorization", "Bearer " + cfg.haToken)
        x.send()
    }

    // list the cameras and motion sensors, and pick the likely ones if none is chosen yet
    function discover() {
        if (!configured) return
        denied = false
        problem = "Looking for cameras..."
        get("/api/states", function (all) {
            var c = [], m = []
            all.forEach(function (s) {
                var a = s.attributes || {}, item = { id: s.entity_id, name: a.friendly_name || s.entity_id }
                if (s.entity_id.indexOf("camera.") === 0) c.push(item)
                else if (s.entity_id.indexOf("binary_sensor.") === 0
                         && (a.device_class === "motion" || a.device_class === "occupancy" || /motion|person/.test(s.entity_id))) m.push(item)
            })
            cameras = c; sensors = m
            function likely(l) {
                for (var i = 0; i < l.length; i++) if (/door/i.test(l[i].id + l[i].name)) return l[i].id
                return l.length ? l[0].id : ""
            }
            if (cfg.haCamera === "") cfg.haCamera = likely(c)
            if (cfg.haMotion === "") cfg.haMotion = likely(m)
            if (c.length === 0) problem = "Home Assistant has no camera"
            renew()
        })
    }

    function renew() {
        if (!configured || denied || cfg.haCamera === "") return
        get("/api/states/" + cfg.haCamera, function (s) { camToken = (s.attributes && s.attributes.access_token) || "" })
    }
    function picture() {
        return camToken === "" ? "" : baseUrl() + "/api/camera_proxy/" + cfg.haCamera + "?token=" + camToken
    }
    onViewersChanged: if (viewers > 0 && camToken === "") renew()
    Timer { interval: 60000; repeat: true; running: ha.viewers > 0; onTriggered: ha.renew() }

    function reset() { denied = false; problem = ""; camToken = ""; seenState = ""; moving = false }
    Connections {
        target: ha.cfg
        onHaHostChanged: ha.reset()
        onHaTokenChanged: ha.reset()
        onHaCameraChanged: { ha.camToken = ""; ha.renew() }
        onHaMotionChanged: { ha.seenState = ""; ha.moving = false }
    }

    function take(s) {
        var changed = s.last_changed !== seenChange
        sensorName = (s.attributes && s.attributes.friendly_name) || cfg.haMotion
        // a new "on", or a whole on-and-off that happened between two looks
        var alert = seenState !== "" && changed && (s.state === "on" || (s.state === "off" && seenState === "off"))
        seenState = s.state; seenChange = s.last_changed
        moving = s.state === "on"
        if (alert && Date.now() - lastAlert > 20000) { lastAlert = Date.now(); motion() }
    }
    Timer {
        interval: ha.mon.appActive ? 1500 : 3000; repeat: true; triggeredOnStart: true
        running: ha.configured && !ha.denied && ha.cfg.motionAlert && ha.cfg.haMotion !== ""
        onTriggered: {
            if (ha.polling) return
            ha.polling = true
            ha.get("/api/states/" + ha.cfg.haMotion, function (s) { ha.polling = false; ha.take(s) }, function () { ha.polling = false })
        }
    }
}
