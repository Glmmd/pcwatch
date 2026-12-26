import QtQuick 2.12
import Lomiri.Components 1.3
import "."

// The personal main page: widgets on a grid. Hold one (or tap the gear) to move, resize, add or remove.
// Sideways the grid is 8 x 6, upright 4 x 10; each has its own arrangement and both always fit the screen.
Item {
    id: home
    property var mon
    property var link
    property var weather
    property var tools
    property var casa
    property var ha
    signal cameraRequested()
    signal open(string page)
    signal deckRequested()
    signal overviewRequested()
    property bool editing: false
    property string panel: ""        // "add" | "presets" while editing
    property string hint: ""

    readonly property var s: mon.status
    readonly property bool land: width > height
    readonly property int gridW: land ? 8 : 4
    readonly property int gridH: land ? 6 : 10
    readonly property real gap: units.gu(0.9)
    readonly property real barH: editing ? units.gu(6) : 0
    readonly property real cw: (width - gap * (gridW + 1)) / gridW
    readonly property real ch: (height - barH - gap * (gridH + 1)) / gridH

    // l / p = default [width, height] sideways / upright; min = smallest useful size
    readonly property var all: [
        { id: "clock", name: "Clock", l: [4, 4], p: [4, 3], min: [2, 2] },
        { id: "analog", name: "Analog clock", l: [3, 3], p: [2, 2], min: [2, 2] },
        { id: "media", name: "Media", l: [4, 3], p: [4, 2], min: [2, 2] },
        { id: "claude", name: "Claude Code", l: [4, 3], p: [4, 3], min: [2, 1] },
        { id: "screens", name: "Brightness", l: [4, 2], p: [4, 2], min: [2, 2] },
        { id: "camera", name: "Camera", l: [4, 3], p: [4, 3], min: [2, 2] },
        { id: "pc", name: "PC", l: [2, 2], p: [2, 2], min: [2, 1] },
        { id: "shortcuts", name: "Shortcuts", l: [4, 2], p: [4, 2], min: [2, 1] },
        { id: "forecast", name: "Forecast", l: [4, 2], p: [4, 2], min: [2, 2] },
        { id: "notifs", name: "Notifications", l: [4, 2], p: [4, 3], min: [2, 1] },
        { id: "notes", name: "Notes", l: [4, 2], p: [4, 2], min: [2, 1] },
        { id: "server", name: "Home server", l: [2, 2], p: [2, 2], min: [1, 1] },
        { id: "timer", name: "Timer", l: [2, 2], p: [2, 2], min: [1, 1] },
        { id: "pomodoro", name: "Pomodoro", l: [2, 2], p: [2, 2], min: [1, 1] }
    ]
    // id:x,y,w,h
    readonly property var presets: [
        { name: "PhoneBox", l: "clock:0,0,4,4;media:4,0,4,3;claude:4,3,4,3;pc:0,4,2,2;timer:2,4,2,2",
                            p: "clock:0,0,4,3;media:0,3,4,2;claude:0,5,4,3;pc:0,8,2,2;timer:2,8,2,2" },
        { name: "Coding",   l: "claude:0,0,4,4;clock:4,0,4,2;media:4,2,4,2;shortcuts:0,4,4,2;pc:4,4,2,2;pomodoro:6,4,2,2",
                            p: "claude:0,0,4,4;clock:0,4,4,2;media:0,6,4,2;pc:0,8,2,2;pomodoro:2,8,2,2" },
        { name: "Media",    l: "media:0,0,5,4;clock:5,0,3,4;shortcuts:0,4,4,2;forecast:4,4,4,2",
                            p: "media:0,0,4,3;clock:0,3,4,3;forecast:0,6,4,2;shortcuts:0,8,4,2" },
        { name: "Monitor",  l: "clock:0,0,4,3;pc:4,0,4,3;server:0,3,3,3;notifs:3,3,5,3",
                            p: "clock:0,0,4,3;pc:0,3,4,2;server:0,5,4,2;notifs:0,7,4,3" },
        { name: "Calm",     l: "clock:0,0,4,6;forecast:4,0,4,3;notes:4,3,4,3",
                            p: "clock:0,0,4,4;forecast:0,4,4,3;notes:0,7,4,3" }
    ]

    // single deck buttons have ids like key_mute or key_run-<shortcut>
    function info(id) {
        if (id.indexOf("key_") === 0) return { id: id, l: [1, 1], p: [1, 1], min: [1, 1] }
        for (var i = 0; i < all.length; i++) if (all[i].id === id)
            // upright sliders also fit in a narrow tile
            return id === "screens" && mon.cfg.screensVertical ? { id: id, l: all[i].l, p: all[i].p, min: [1, 2] } : all[i]
        return null
    }
    function keyOf(wid) {
        var what = wid.substring(4)
        if (what.indexOf("run-") !== 0) return { kind: what }
        var id = decodeURIComponent(what.substring(4))
        for (var i = 0; i < link.deck.length; i++) if (link.deck[i].id === id) return logic.shortcut(link.deck[i])
        return null
    }
    readonly property var buttonChoices: link.deck.map(function (s) { return { wid: "key_run-" + encodeURIComponent(s.id), name: s.label } })
        .concat(logic.builtins.map(function (k) { return { wid: "key_" + k, name: ({ playpause: "Play / pause", mute: "Mute", micmute: "Microphone", prev: "Previous",
            next: "Next", voldown: "Quieter", volup: "Louder", apps: "App volumes", restart: "Restart PC", shutdown: "Shut down" })[k] } }))
    DeckLogic { id: logic; link: home.link; onOpen: home.open(what) }
    function parse(text) {
        var out = []
        var parts = text.split(";")
        for (var i = 0; i < parts.length; i++) {
            var m = /^([^:;]+):(\d+),(\d+),(\d+),(\d+)$/.exec(parts[i])
            if (m && info(m[1])) out.push({ id: m[1], x: +m[2], y: +m[3], w: +m[4], h: +m[5] })
        }
        return out.filter(function (r) { return r.x + r.w <= gridW && r.y + r.h <= gridH })
    }
    function text(list) { return list.map(function (r) { return r.id + ":" + r.x + "," + r.y + "," + r.w + "," + r.h }).join(";") }
    function save(list) { if (land) mon.cfg.layoutL = text(list); else mon.cfg.layoutP = text(list) }

    // nothing saved yet: follow the older "which widgets" setting
    function initial() {
        var key = land ? "l" : "p"
        if (mon.cfg.home === "") return parse(presets[0][key])
        var ids = mon.cfg.home.split(",").map(function (id) { return ["cpu", "gpu", "ram", "net", "disk"].indexOf(id) >= 0 ? "pc" : id })
        var out = []
        ids.forEach(function (id) {
            var d = info(id)
            if (!d || out.some(function (r) { return r.id === id })) return
            var spot = findSpot(out, d[key][0], d[key][1], 0, 0) || findSpot(out, d.min[0], d.min[1], 0, 0)
            if (spot) out.push({ id: id, x: spot.x, y: spot.y, w: spot.w, h: spot.h })
        })
        return out.length ? out : parse(presets[0][key])
    }
    readonly property var tiles: {
        var saved = land ? mon.cfg.layoutL : mon.cfg.layoutP
        return saved === "" ? initial() : parse(saved)
    }
    readonly property var places: { var m = {}; for (var i = 0; i < tiles.length; i++) m[tiles[i].id] = tiles[i]; return m }
    // changes only when a widget is added or removed, so moving does not rebuild them
    property var ids: []
    onTilesChanged: {
        var n = tiles.map(function (r) { return r.id })
        if (n.slice().sort().join() !== ids.slice().sort().join()) ids = n
    }
    Component.onCompleted: ids = tiles.map(function (r) { return r.id })

    function overlap(a, b) { return a.x < b.x + b.w && b.x < a.x + a.w && a.y < b.y + b.h && b.y < a.y + a.h }
    function free(list, r) {
        if (r.x < 0 || r.y < 0 || r.x + r.w > gridW || r.y + r.h > gridH) return false
        for (var i = 0; i < list.length; i++) if (overlap(list[i], r)) return false
        return true
    }
    function findSpot(list, w, h, nearX, nearY) {
        var best = null, dist = 1e9
        for (var y = 0; y + h <= gridH; y++) for (var x = 0; x + w <= gridW; x++) {
            var r = { x: x, y: y, w: w, h: h }
            var d = Math.abs(x - nearX) + Math.abs(y - nearY) * 1.01
            if (d < dist && free(list, r)) { best = r; dist = d }
        }
        return best
    }
    // The layout after putting widget `id` at r; widgets in the way swap or move aside. null = no room.
    function arrange(id, r) {
        if (r.x < 0 || r.y < 0 || r.x + r.w > gridW || r.y + r.h > gridH) return null
        var old = places[id]
        var moved = { id: id, x: r.x, y: r.y, w: r.w, h: r.h }
        var stay = [moved], hit = []
        tiles.forEach(function (t) { if (t.id === id) return; if (overlap(t, moved)) hit.push(t); else stay.push(t) })
        if (hit.length === 1 && old) {      // simple case: trade places
            var sw = { id: hit[0].id, x: old.x, y: old.y, w: hit[0].w, h: hit[0].h }
            if (free(stay, sw)) return stay.concat([sw])
        }
        for (var i = 0; i < hit.length; i++) {
            var t = hit[i], d = info(t.id)
            var spot = findSpot(stay, t.w, t.h, t.x, t.y) || findSpot(stay, d.min[0], d.min[1], t.x, t.y)
            if (!spot) return null
            stay.push({ id: t.id, x: spot.x, y: spot.y, w: spot.w, h: spot.h })
        }
        return stay
    }
    function remove(id) { if (tiles.length > 1) save(tiles.filter(function (t) { return t.id !== id })) }
    function add(id) {
        var d = info(id), size = land ? d.l : d.p
        var spot = findSpot(tiles, size[0], size[1], 0, 0) || findSpot(tiles, d.min[0], d.min[1], 0, 0)
        if (!spot) { hint = "No room: make a widget smaller or remove one"; hintTimer.restart(); return }
        save(tiles.concat([{ id: id, x: spot.x, y: spot.y, w: spot.w, h: spot.h }]))
        if (panel !== "keys") panel = ""
    }
    Timer { id: hintTimer; interval: 3000; onTriggered: home.hint = "" }
    onEditingChanged: { panel = ""; hint = "" }
    onLandChanged: panel = ""

    function gpu() {
        var l = s && s.cooling ? s.cooling : []
        for (var i = 0; i < l.length; i++) if (l[i].name.indexOf("GPU") >= 0) return l[i]
        return null
    }
    function px(cell) { return gap + cell * (cw + gap) }
    function py(cell) { return gap + cell * (ch + gap) }
    function pw(n) { return n * cw + (n - 1) * gap }
    function ph(n) { return n * ch + (n - 1) * gap }

    Item {
        id: board
        anchors.fill: parent

        // where the widget would land while it is dragged: green fits, red does not
        Rectangle {
            id: ghost
            property var r: null
            property bool ok: false
            visible: r !== null
            x: r ? home.px(r.x) : 0; y: r ? home.py(r.y) : 0
            width: r ? home.pw(r.w) : 0; height: r ? home.ph(r.h) : 0
            radius: units.gu(2.2); color: ok ? "#3322c55e" : "#33ef4444"
            border.width: 2; border.color: ok ? Skin.ok : Skin.bad
        }

        Repeater {
            model: home.ids
            delegate: Item {
                id: slot
                readonly property string wid: modelData
                readonly property var g: home.places[wid] || { x: 0, y: 0, w: 1, h: 1 }
                property real dx: 0
                property real dy: 0
                property real dw: 0
                property real dh: 0
                property bool busy: false
                x: home.px(g.x) + dx; y: home.py(g.y) + dy
                width: home.pw(g.w) + dw; height: home.ph(g.h) + dh
                z: busy ? 5 : 1
                opacity: busy ? 0.85 : 1

                Loader {
                    anchors.fill: parent
                    sourceComponent: slot.wid.indexOf("key_") === 0 ? cKey : ({ pc: cPc, clock: cClock, analog: cAnalog, media: cMedia, claude: cClaude, shortcuts: cKeys,
                        forecast: cForecast, screens: cScreens, camera: cCamera, notes: cNotes, notifs: cNotifs, server: cServer, timer: cTimer, pomodoro: cPomo })[slot.wid]
                    onLoaded: if (slot.wid.indexOf("key_") === 0) item.wid = slot.wid
                }

                // ---- editing handles ----
                Rectangle {
                    visible: home.editing
                    anchors.fill: parent
                    radius: units.gu(2.2); color: "#12ffffff"; border.width: 2; border.color: Skin.accent
                    MouseArea {
                        anchors.fill: parent; preventStealing: true
                        property point from
                        function target() {
                            return { x: Math.max(0, Math.min(home.gridW - slot.g.w, Math.round((slot.x - home.gap) / (home.cw + home.gap)))),
                                     y: Math.max(0, Math.min(home.gridH - slot.g.h, Math.round((slot.y - home.gap) / (home.ch + home.gap)))),
                                     w: slot.g.w, h: slot.g.h }
                        }
                        onPressed: { from = mapToItem(board, mouse.x, mouse.y); slot.busy = true }
                        onPositionChanged: {
                            var p = mapToItem(board, mouse.x, mouse.y)
                            slot.dx = p.x - from.x; slot.dy = p.y - from.y
                            var r = target(); ghost.r = r; ghost.ok = home.arrange(slot.wid, r) !== null
                        }
                        onReleased: finish(true)
                        onCanceled: finish(false)
                        function finish(keep) {
                            var next = keep && ghost.r ? home.arrange(slot.wid, target()) : null
                            ghost.r = null; slot.busy = false; slot.dx = 0; slot.dy = 0
                            if (next) home.save(next)
                        }
                    }
                    Rectangle {
                        anchors { left: parent.left; top: parent.top; margins: units.gu(0.5) }
                        width: units.gu(3.4); height: width; radius: width / 2; color: Skin.bad
                        PLabel { anchors.centerIn: parent; text: "✕"; color: "white" }
                        MouseArea { anchors.fill: parent; anchors.margins: -units.gu(0.6); onClicked: home.remove(slot.wid) }
                    }
                    // sliders lying or standing
                    Rectangle {
                        visible: slot.wid === "screens"
                        anchors { right: parent.right; top: parent.top; margins: units.gu(0.5) }
                        width: units.gu(3.4); height: width; radius: width / 2; color: Skin.accent
                        PLabel { anchors.centerIn: parent; text: home.mon.cfg.screensVertical ? "↔" : "↕"; color: "#06080b"; textSize: Label.Large }
                        MouseArea { anchors.fill: parent; anchors.margins: -units.gu(0.6); onClicked: home.mon.cfg.screensVertical = !home.mon.cfg.screensVertical }
                    }
                    Rectangle {
                        anchors { right: parent.right; bottom: parent.bottom; margins: units.gu(0.4) }
                        width: units.gu(4); height: width; radius: width / 2; color: Skin.accent
                        PLabel { anchors.centerIn: parent; text: "⤡"; color: "#06080b"; textSize: Label.Large }
                        MouseArea {
                            anchors.fill: parent; anchors.margins: -units.gu(1); preventStealing: true
                            property point from
                            function target() {
                                var m = home.info(slot.wid).min
                                return { x: slot.g.x, y: slot.g.y,
                                         w: Math.max(m[0], Math.min(home.gridW - slot.g.x, Math.round((slot.width + home.gap) / (home.cw + home.gap)))),
                                         h: Math.max(m[1], Math.min(home.gridH - slot.g.y, Math.round((slot.height + home.gap) / (home.ch + home.gap)))) }
                            }
                            onPressed: { from = mapToItem(board, mouse.x, mouse.y); slot.busy = true }
                            onPositionChanged: {
                                var p = mapToItem(board, mouse.x, mouse.y)
                                slot.dw = Math.max(-home.pw(slot.g.w) + home.cw * 0.6, p.x - from.x)
                                slot.dh = Math.max(-home.ph(slot.g.h) + home.ch * 0.6, p.y - from.y)
                                var r = target(); ghost.r = r; ghost.ok = home.arrange(slot.wid, r) !== null
                            }
                            onReleased: finish(true)
                            onCanceled: finish(false)
                            function finish(keep) {
                                var next = keep && ghost.r ? home.arrange(slot.wid, target()) : null
                                ghost.r = null; slot.busy = false; slot.dw = 0; slot.dh = 0
                                if (next) home.save(next)
                            }
                        }
                    }
                }
            }
        }
    }

    // customise button (holding a widget does the same)
    Rectangle {
        visible: !home.editing
        anchors { right: parent.right; top: parent.top; margins: units.gu(0.4) }
        width: units.gu(3.8); height: width; radius: width / 2
        color: "#cc11151b"; border.width: 1; border.color: Skin.cardBorder
        Icon { anchors.centerIn: parent; width: units.gu(2); height: width; name: "settings"; color: Skin.sub }
        MouseArea { anchors.fill: parent; anchors.margins: -units.gu(0.6); onClicked: home.editing = true }
    }

    // ---- widgets ----
    Component { id: cClock; HomeTile {
        caption: "Clock"; tint: "#818cf8"
        onHeld: home.editing = true
        HomeClock { anchors.fill: parent; mon: home.mon; link: home.link; weather: home.weather; onWeatherTapped: home.open("today") }
    } }
    Component { id: cAnalog; HomeTile {
        tint: "#818cf8"
        onHeld: home.editing = true
        HomeAnalog { anchors.fill: parent; mon: home.mon }
    } }
    Component { id: cMedia; HomeTile {
        caption: "Media"; tint: "#e879f9"
        onHeld: home.editing = true
        HomeMedia { anchors.fill: parent; link: home.link }
    } }
    Component { id: cClaude; HomeTile {
        caption: "Claude Code"; tint: "#fb923c"
        onHeld: home.editing = true
        HomeClaude { anchors.fill: parent; link: home.link; k: parent.parent.k }
    } }
    Component { id: cScreens; HomeTile {
        caption: "Brightness"; tint: "#facc15"
        onHeld: home.editing = true
        HomeScreens { anchors.fill: parent; link: home.link; vertical: home.mon.cfg.screensVertical }
    } }
    Component { id: cCamera; HomeTile {
        caption: "Camera"; tint: "#f87171"
        note: home.ha.moving ? "● motion" : ""
        onHeld: home.editing = true
        onTapped: home.cameraRequested()
        HomeCamera { anchors.fill: parent; ha: home.ha }
    } }
    Component { id: cPc; HomeTile {
        caption: "PC"; tint: "#2dd4bf"
        onHeld: home.editing = true
        onTapped: home.overviewRequested()
        Grid {
            id: pcg
            anchors.fill: parent
            columns: parent.width < units.gu(15) ? 1 : parent.height < units.gu(7) && parent.width >= units.gu(30) ? 4 : 2
            rowSpacing: units.gu(0.3); columnSpacing: units.gu(0.8)
            readonly property var g: home.gpu()
            readonly property int lines: Math.ceil(4 / columns)
            readonly property real cw: (width - columnSpacing * (columns - 1)) / columns
            readonly property real chh: (height - rowSpacing * (lines - 1)) / lines
            PcStat { width: pcg.cw; height: pcg.chh; name: "CPU"; tint: "#2dd4bf"; value: home.s ? Math.round(home.s.cpu) + "%" : "-" }
            PcStat { width: pcg.cw; height: pcg.chh; name: "GPU"; tint: "#84cc16"; value: pcg.g && pcg.g.c >= 0 ? Math.round(pcg.g.c) + "°C" : "-" }
            PcStat { width: pcg.cw; height: pcg.chh; name: "RAM"; tint: "#a78bfa"; value: home.s ? Math.round(home.s.memPct) + "%" : "-" }
            PcStat { width: pcg.cw; height: pcg.chh; name: "Down"; tint: "#f59e0b"; value: home.s ? home.mon.rate(home.s.netRx).replace("/s", "") : "-" }
        }
    } }
    Component { id: cNotifs; HomeTile {
        caption: "Notifications"; tint: "#38bdf8"
        onHeld: home.editing = true
        onTapped: home.open("notifs")
        readonly property var l: home.link.notes
        PLabel { visible: l.length === 0; width: parent.width; wrapMode: Text.Wrap; color: Skin.sub; font.pixelSize: units.gu(1.6) * parent.parent.k; text: home.link.notesOn ? "No notifications" : "Switched off on the PC" }
        Column {
            id: nl
            width: parent.width
            readonly property real px: units.gu(1.55) * k
            Repeater {
                model: Math.min(l.length, Math.max(1, Math.floor((nl.parent.height - (nl.parent.height > units.gu(7) ? units.gu(4) : 0)) / (nl.px * 1.45))))
                delegate: PLabel {
                    width: nl.width; elide: Text.ElideRight; color: Skin.text; font.pixelSize: nl.px; textFormat: Text.PlainText
                    text: index < l.length ? l[index].app + ":  " + l[index].title : ""
                }
            }
        }
        PButton { visible: l.length > 0 && parent.height > units.gu(7); anchors { right: parent.right; bottom: parent.bottom } small: true; tone: "neutral"; text: "Clear"; onClicked: home.link.clearNotes() }
    } }
    Component { id: cServer; HomeTile {
        caption: "Home server"; tint: "#f472b6"
        note: width < units.gu(20) || !home.casa.online ? "" : "online"
        onHeld: home.editing = true
        onTapped: home.open("server")
        readonly property var u: home.casa.util
        PLabel { id: big; width: parent.width; height: parent.height * 0.62; color: Skin.text; font.weight: Font.DemiBold; verticalAlignment: Text.AlignBottom
            fontSizeMode: Text.Fit; minimumPixelSize: units.gu(1); font.pixelSize: units.gu(9)
            text: u ? Math.round(u.cpu.percent) + "% CPU" : "-" }
        PLabel { anchors.top: big.bottom; width: parent.width; height: parent.height * 0.34; color: Skin.sub
            fontSizeMode: Text.Fit; minimumPixelSize: units.gu(1); font.pixelSize: units.gu(3.5)
            text: u ? "RAM " + Math.round(u.mem.usedPercent) + "%" + (u.cpu.temperature > 0 ? "  ·  " + Math.round(u.cpu.temperature) + "°C" : "") : (home.casa.configured ? home.casa.error : "not set up") }
    } }
    Component { id: cTimer; HomeTile {
        caption: "Timer"; tint: "#fb7185"
        note: width < units.gu(18) ? "" : home.tools.tEnd !== 0 ? "tap to stop" : "tap +5 min"
        onHeld: home.editing = true
        onTapped: home.tools.tEnd !== 0 ? home.tools.stopTimer() : home.tools.addTimer(5)
        PLabel { anchors.fill: parent; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter; fontSizeMode: Text.Fit; minimumPixelSize: units.gu(1.2); font.pixelSize: units.gu(20); text: home.tools.mmss(home.tools.tSecs); color: Skin.text; font.weight: Font.Light }
    } }
    Component { id: cPomo; HomeTile {
        caption: "Pomodoro"; tint: "#fb923c"
        note: width < units.gu(20) ? "" : (home.tools.work ? "focus" : "break") + (home.tools.running ? "" : " · tap")
        onHeld: home.editing = true
        onTapped: home.tools.togglePomo()
        PLabel { anchors.fill: parent; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter; fontSizeMode: Text.Fit; minimumPixelSize: units.gu(1.2); font.pixelSize: units.gu(20); text: home.tools.mmss(home.tools.pSecs); color: Skin.text; font.weight: Font.Light }
    } }
    Component { id: cKeys; HomeTile {
        caption: "Shortcuts"; tint: "#2dd4bf"
        onHeld: home.editing = true
        onTapped: home.deckRequested()
        Grid {
            id: kg
            anchors.fill: parent
            columns: Math.max(1, Math.floor(width / units.gu(10)))
            readonly property int lines: Math.max(1, Math.floor(height / units.gu(8)))
            readonly property real keyH: (height - spacing * (lines - 1)) / lines
            spacing: units.gu(0.8)
            Repeater {
                model: Math.min(home.link.deck.length, kg.columns * kg.lines)
                delegate: DeckKey {
                    readonly property var d: index < home.link.deck.length ? home.link.deck[index] : null
                    width: (kg.width - kg.spacing * (kg.columns - 1)) / kg.columns; height: kg.keyH
                    label: !d ? "" : logic.confirmId === d.id ? "Tap again" : kg.keyH > units.gu(7) ? d.label : ""
                    active: d !== null && logic.confirmId === d.id
                    icon: d ? (d.icon || ({ browser: "stock_website", terminal: "terminal-app-symbolic", files: "document-open", editor: "compose", desktop: "computer-symbolic", copy: "edit-copy", paste: "edit-paste", lock: "system-lock-screen", sleep: "system-suspend" })[d.id] || "view-grid-symbolic") : ""
                    tint: d && d.color !== "" ? d.color : Skin.accent
                    onClicked: if (d) logic.press(logic.shortcut(d))
                }
            }
        }
    } }
    Component { id: cForecast; HomeTile {
        id: fc
        caption: "Today"; tint: "#60a5fa"
        note: home.weather.city
        onHeld: home.editing = true
        onTapped: home.open("today")
        readonly property int count: Math.max(3, Math.min(8, Math.floor(width / units.gu(7))))
        PLabel { visible: !home.weather.ok; text: "Tap to set your city"; color: Skin.sub }
        Row {
            anchors.centerIn: parent
            width: parent.width
            Repeater {
                model: home.weather.ok ? home.weather.hours(fc.count) : []
                delegate: Column {
                    width: parent.width / fc.count; spacing: units.gu(0.5)
                    PLabel { anchors.horizontalCenter: parent.horizontalCenter; text: index === 0 ? "Now" : modelData.time; color: Skin.sub; font.pixelSize: units.gu(1.3) * fc.k }
                    Icon { visible: fc.height > units.gu(11); anchors.horizontalCenter: parent.horizontalCenter; width: units.gu(3.2) * fc.k; height: width; name: home.weather.icon(modelData.code, modelData.isDay); color: home.weather.tint(modelData.code, modelData.isDay) }
                    PLabel { anchors.horizontalCenter: parent.horizontalCenter; text: Math.round(modelData.t) + "°"; color: Skin.text; font.pixelSize: units.gu(2) * fc.k }
                    PLabel { visible: fc.height > units.gu(17); anchors.horizontalCenter: parent.horizontalCenter; text: modelData.rain + "%"; color: "#60a5fa"; font.pixelSize: units.gu(1.3) * fc.k }
                }
            }
        }
    } }
    Component { id: cNotes; HomeTile {
        caption: "Notes"; tint: "#eab308"
        onHeld: home.editing = true
        onTapped: home.open("today")
        PLabel { anchors.fill: parent; wrapMode: Text.Wrap; elide: Text.ElideRight; color: home.mon.cfg.notes === "" ? Skin.sub : Skin.text; text: home.mon.cfg.notes === "" ? "Tap to write a note" : home.mon.cfg.notes }
    } }

    // ---- one deck button ----
    Component { id: cKey; Item {
        id: kw
        property string wid: ""
        readonly property var key: wid === "" ? null : home.keyOf(wid)
        DeckKey {
            anchors.fill: parent
            iconMax: units.gu(10)
            label: kw.height < units.gu(7) ? "" : kw.key ? logic.label(kw.key) : "Not available"
            icon: kw.key ? logic.iconOf(kw.key) : "help"
            tint: kw.key ? logic.tintOf(kw.key) : Skin.sub
            active: kw.key !== null && logic.isActive(kw.key)
            onClicked: if (kw.key) logic.press(kw.key)
            onHeld: home.editing = true
        }
    } }

    // ---- editing: bottom bar and its two lists ----
    Row {
        visible: home.editing
        anchors { bottom: parent.bottom; horizontalCenter: parent.horizontalCenter; bottomMargin: units.gu(0.8) }
        spacing: units.gu(1)
        PButton { small: true; tone: "neutral"; text: "+ Widget"; onClicked: home.panel = home.panel === "add" ? "" : "add" }
        PButton { small: true; tone: "neutral"; text: "+ Button"; onClicked: home.panel = home.panel === "keys" ? "" : "keys" }
        PButton { small: true; tone: "neutral"; text: "Presets"; onClicked: home.panel = home.panel === "presets" ? "" : "presets" }
        PButton { small: true; text: "Done"; onClicked: home.editing = false }
    }
    Rectangle {
        visible: home.editing && (home.panel !== "" || home.hint !== "")
        anchors { bottom: parent.bottom; bottomMargin: home.barH + units.gu(0.8); horizontalCenter: parent.horizontalCenter }
        z: 10
        width: Math.min(parent.width - units.gu(3), units.gu(70)); height: pc.height + units.gu(2.4)
        radius: units.gu(2); color: "#f5141820"; border.width: 1; border.color: Skin.accent
        MouseArea { anchors.fill: parent }
        Column {
            id: pc
            anchors.centerIn: parent
            width: parent.width - units.gu(2.4); spacing: units.gu(1)
            PLabel {
                width: parent.width; wrapMode: Text.Wrap; color: Skin.sub; textSize: Label.Small
                text: home.hint !== "" ? home.hint : home.panel === "keys" ? "Tap a deck button to put it on Home" : home.panel === "add" ? (home.tiles.length < home.all.length ? "Tap to add" : "Every widget is already on the screen")
                      : "A preset replaces the current arrangement"
            }
            Flow {
                width: parent.width; spacing: units.gu(0.8)
                Repeater {
                    model: home.panel === "add" ? home.all.filter(function (w) { return !home.places[w.id] }) : []
                    delegate: PButton { small: true; tone: "neutral"; text: "+ " + modelData.name; onClicked: home.add(modelData.id) }
                }
                Repeater {
                    model: home.panel === "keys" ? home.buttonChoices.filter(function (b) { return !home.places[b.wid] }) : []
                    delegate: PButton { small: true; tone: "neutral"; text: "+ " + modelData.name; onClicked: home.add(modelData.wid) }
                }
                Repeater {
                    model: home.panel === "presets" ? home.presets : []
                    delegate: PButton { small: true; tone: "neutral"; text: modelData.name; onClicked: { mon.cfg.layoutL = modelData.l; mon.cfg.layoutP = modelData.p; home.panel = "" } }
                }
            }
        }
    }
}
