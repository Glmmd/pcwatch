import QtQuick 2.12
import Lomiri.Components 1.3
import "."

// Full-screen control deck: pages of keys, swipe sideways for more. Hold a key (or tap the gear) to move,
// resize, recolour or remove keys. Sideways and upright each keep their own arrangement.
Item {
    id: page
    property var mon
    property var link
    signal scanRequested()
    signal open(string page)
    DeckLogic { id: logic; link: page.link; onOpen: page.open(what) }
    readonly property bool land: width > height
    // half-size cells: a normal key is 2 x 2, the smallest 1 x 1
    readonly property int gridW: land ? 8 : 6
    readonly property int gridH: land ? 6 : 8
    readonly property real gap: units.gu(1.2)
    readonly property var swatches: ["#60a5fa", "#2dd4bf", "#84cc16", "#f59e0b", "#ef4444", "#f472b6", "#a78bfa", "#94a3b8"]

    property bool editing: false
    property string selected: ""
    property bool adding: false
    property string hint: ""
    Timer { id: hintTimer; interval: 3000; onTriggered: page.hint = "" }
    function say(t) { hint = t; hintTimer.restart() }
    onEditingChanged: { selected = ""; adding = false; hint = "" }
    onVisibleChanged: if (!visible) editing = false

    // Rebuilt only when the PC's list changes, so keys are not recreated on every poll.
    property string listKey: ""
    property var keys: []
    function widOf(k) { return k.kind === "run" ? "run-" + encodeURIComponent(k.id) : k.kind }
    function rebuild() {
        var d = link.deck, j = JSON.stringify(d)
        if (j === listKey) return
        listKey = j
        var out = d.map(logic.shortcut)
        ;logic.builtins.forEach(function (k) { out.push({ kind: k }) })
        keys = out
    }
    Connections { target: link; onState_Changed: page.rebuild() }
    Component.onCompleted: rebuild()
    readonly property var byWid: { var m = {}; for (var i = 0; i < keys.length; i++) m[widOf(keys[i])] = keys[i]; return m }

    // ---- the arrangement: "wid:page,x,y,w,h;..." ----
    readonly property var hidden: mon.cfg.deckHidden === "" ? [] : mon.cfg.deckHidden.split(";")
    readonly property var colors: {
        var m = {}
        mon.cfg.deckColors.split(";").forEach(function (p) { var a = p.split("="); if (a.length === 2) m[a[0]] = a[1] })
        return m
    }
    function parse(text) {
        var out = []
        text.split(";").forEach(function (p) {
            var m = /^([^:;]+):(\d+),(\d+),(\d+),(\d+),(\d+)$/.exec(p)
            if (m) out.push({ id: m[1], p: +m[2], x: +m[3], y: +m[4], w: +m[5], h: +m[6] })
        })
        return out
    }
    function overlap(a, b) { return a.p === b.p && a.x < b.x + b.w && b.x < a.x + a.w && a.y < b.y + b.h && b.y < a.y + a.h }
    function free(list, r) {
        if (r.x < 0 || r.y < 0 || r.x + r.w > gridW || r.y + r.h > gridH) return false
        for (var i = 0; i < list.length; i++) if (overlap(list[i], r)) return false
        return true
    }
    function findSpot(list, p, w, h, nearX, nearY) {
        var best = null, dist = 1e9
        for (var y = 0; y + h <= gridH; y++) for (var x = 0; x + w <= gridW; x++) {
            var r = { p: p, x: x, y: y, w: w, h: h }
            var d = Math.abs(x - nearX) + Math.abs(y - nearY) * 1.01
            if (d < dist && free(list, r)) { best = r; dist = d }
        }
        return best
    }
    // first free place for a normal key, on the earliest page that has one
    function place(list, id) {
        for (var p = 0; ; p++) {
            var best = null
            for (var y = 0; !best && y + 2 <= gridH; y += 1) for (var x = 0; !best && x + 2 <= gridW; x += 1)
                if (free(list, { p: p, x: x, y: y, w: 2, h: 2 })) best = { id: id, p: p, x: x, y: y, w: 2, h: 2 }
            if (best) return best
        }
    }
    // saved places first; keys that have none (new on the PC, or never arranged) fill the gaps
    readonly property var tiles: {
        var saved = parse(land ? mon.cfg.deckL : mon.cfg.deckP)
        var out = [], have = {}
        saved.forEach(function (t) {
            if (byWid[t.id] && !have[t.id] && hidden.indexOf(t.id) < 0 && free(out, t)) { out.push(t); have[t.id] = true }
        })
        keys.forEach(function (k) {
            var id = widOf(k)
            if (!have[id] && hidden.indexOf(id) < 0) { out.push(place(out, id)); have[id] = true }
        })
        return out
    }
    readonly property var places: { var m = {}; for (var i = 0; i < tiles.length; i++) m[tiles[i].id] = tiles[i]; return m }
    readonly property int pageCount: tiles.reduce(function (n, t) { return Math.max(n, t.p + 1) }, 1)
    function save(list) {
        var used = []                      // drop pages that became empty
        list.forEach(function (t) { if (used.indexOf(t.p) < 0) used.push(t.p) })
        used.sort(function (a, b) { return a - b })
        var s = list.map(function (t) { return t.id + ":" + used.indexOf(t.p) + "," + t.x + "," + t.y + "," + t.w + "," + t.h }).join(";")
        if (land) mon.cfg.deckL = s; else mon.cfg.deckP = s
    }
    // The arrangement after putting key `id` at r; keys in the way swap, move aside, or go on to a later
    // page when this one is full (keeping their size). null = it would not fit on the page.
    function arrange(id, r) {
        if (r.x < 0 || r.y < 0 || r.x + r.w > gridW || r.y + r.h > gridH) return null
        var old = places[id]
        var moved = { id: id, p: r.p, x: r.x, y: r.y, w: r.w, h: r.h }
        var stay = [moved], hit = []
        tiles.forEach(function (t) { if (t.id === id) return; if (overlap(t, moved)) hit.push(t); else stay.push(t) })
        if (hit.length === 1 && old) {
            var sw = { id: hit[0].id, p: old.p, x: old.x, y: old.y, w: hit[0].w, h: hit[0].h }
            if (free(stay, sw)) return stay.concat([sw])
        }
        for (var i = 0; i < hit.length; i++) {
            var t = hit[i]
            var spot = null
            for (var p = t.p; !spot; p++) spot = findSpot(stay, p, t.w, t.h, t.x, t.y)
            stay.push({ id: t.id, p: spot.p, x: spot.x, y: spot.y, w: spot.w, h: spot.h })
        }
        return stay
    }
    function remove(id) {
        if (tiles.length < 2) return
        save(tiles.filter(function (t) { return t.id !== id }))
        mon.cfg.deckHidden = hidden.concat([id]).join(";")
        selected = ""
    }
    function add(id) {
        var list = tiles.slice(), spot = null, p = pages.currentIndex
        spot = findSpot(list, p, 2, 2, 0, 0) || findSpot(list, p, 1, 1, 0, 0)
        if (spot) spot.id = id; else spot = place(list, id)
        save(list.concat([spot]))
        mon.cfg.deckHidden = hidden.filter(function (h) { return h !== id }).join(";")
        selected = id; adding = false
        pages.currentIndex = spot.p
    }
    function toPage(id, step) {
        var t = places[id]
        if (!t) return
        var p = t.p + step
        if (p < 0) return
        var others = tiles.filter(function (o) { return o.id !== id })
        if (p >= pageCount && !others.some(function (o) { return o.p === t.p })) return    // already alone on the last page
        var spot = findSpot(others, p, t.w, t.h, t.x, t.y) || findSpot(others, p, 1, 1, t.x, t.y)
        if (!spot) { say("No room on that page"); return }
        spot.id = id
        var alone = !others.some(function (o) { return o.p === t.p })
        save(others.concat([spot]))
        pages.currentIndex = alone && p > t.p ? p - 1 : p
    }
    function setColor(id, c) {
        var m = {}, k
        for (k in colors) m[k] = colors[k]
        if (c === "") delete m[id]; else m[id] = c
        mon.cfg.deckColors = Object.keys(m).map(function (k) { return k + "=" + m[k] }).join(";")
    }
    function reset() {
        if (land) mon.cfg.deckL = ""; else mon.cfg.deckP = ""
        mon.cfg.deckHidden = ""; mon.cfg.deckColors = ""; selected = ""
    }

    // ---- the editing bar ----
    Flickable {
        id: bar
        visible: page.editing
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: visible ? units.gu(0.8) : 0 }
        height: visible ? units.gu(4.4) : 0
        contentWidth: tools.width; clip: true
        flickableDirection: Flickable.HorizontalFlick
        Row {
            id: tools
            spacing: units.gu(0.8)
            PButton { small: true; text: "Done"; onClicked: page.editing = false }
            PButton { small: true; tone: "neutral"; text: "+ Button"; onClicked: page.adding = !page.adding }
            PButton { small: true; tone: "neutral"; visible: page.selected === ""; text: "Reset deck"; onClicked: resetConfirm.running ? page.reset() : (resetConfirm.start(), page.say("Tap Reset deck again to restore the original")) }
            PButton { small: true; tone: "neutral"; visible: page.selected !== ""; text: "‹ Page"; onClicked: page.toPage(page.selected, -1) }
            PButton { small: true; tone: "neutral"; visible: page.selected !== ""; text: "Page ›"; onClicked: page.toPage(page.selected, 1) }
            Repeater {
                model: page.selected !== "" ? page.swatches : []
                delegate: Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: units.gu(3.6); height: width; radius: width / 2; color: modelData
                    border.width: page.colors[page.selected] === modelData ? 3 : 0; border.color: "white"
                    MouseArea { anchors.fill: parent; onClicked: page.setColor(page.selected, modelData) }
                }
            }
            PButton { small: true; tone: "neutral"; visible: page.selected !== ""; text: "Own colour"; onClicked: page.setColor(page.selected, "") }
        }
    }
    Timer { id: resetConfirm; interval: 3000 }

    ListView {
        id: pages
        anchors { left: parent.left; right: parent.right; top: bar.bottom; bottom: dots.top }
        orientation: ListView.Horizontal
        snapMode: ListView.SnapOneItem
        highlightRangeMode: ListView.StrictlyEnforceRange
        highlightMoveDuration: 250
        boundsBehavior: Flickable.StopAtBounds
        interactive: !page.editing
        cacheBuffer: width * 8
        clip: true
        visible: page.link.ok && page.keys.length > 0
        model: page.pageCount
        delegate: Item {
            id: sheet
            width: pages.width; height: pages.height
            readonly property int pageNo: index
            readonly property real cw: (width - page.gap * (page.gridW + 1)) / page.gridW
            readonly property real ch: (height - page.gap * (page.gridH + 1)) / page.gridH
            function px(c) { return page.gap + c * (cw + page.gap) }
            function py(c) { return page.gap + c * (ch + page.gap) }
            function pw(n) { return n * cw + (n - 1) * page.gap }
            function ph(n) { return n * ch + (n - 1) * page.gap }
            // changes only when a key joins or leaves the page, so moving does not rebuild them
            property var ids: []
            readonly property var wanted: page.tiles.filter(function (t) { return t.p === sheet.pageNo }).map(function (t) { return t.id })
            function sync() { if (wanted.slice().sort().join() !== ids.slice().sort().join()) ids = wanted }
            onWantedChanged: sync()
            Component.onCompleted: sync()

            // where the key would land while it is dragged: green fits, red does not
            Rectangle {
                id: ghost
                property var r: null
                property bool ok: false
                visible: r !== null
                x: r ? sheet.px(r.x) : 0; y: r ? sheet.py(r.y) : 0
                width: r ? sheet.pw(r.w) : 0; height: r ? sheet.ph(r.h) : 0
                radius: units.gu(2.2); color: ok ? "#3322c55e" : "#33ef4444"
                border.width: 2; border.color: ok ? Skin.ok : Skin.bad
            }

            Repeater {
                model: sheet.ids
                delegate: Item {
                    id: slot
                    readonly property string wid: modelData
                    readonly property var g: page.places[wid] || { p: 0, x: 0, y: 0, w: 1, h: 1 }
                    readonly property var k: page.byWid[wid] || null
                    readonly property bool chosen: page.editing && page.selected === wid
                    property real dx: 0
                    property real dy: 0
                    property real dw: 0
                    property real dh: 0
                    property bool busy: false
                    x: sheet.px(g.x) + dx; y: sheet.py(g.y) + dy
                    width: sheet.pw(g.w) + dw; height: sheet.ph(g.h) + dh
                    z: busy ? 5 : chosen ? 2 : 1
                    opacity: busy ? 0.85 : 1

                    DeckKey {
                        anchors.fill: parent
                        iconMax: units.gu(10)
                        label: !slot.k ? "" : logic.isActive(slot.k) || slot.height >= units.gu(8) ? logic.label(slot.k) : ""
                        icon: slot.k ? logic.iconOf(slot.k) : ""
                        tint: page.colors[slot.wid] || (slot.k ? logic.tintOf(slot.k) : Skin.accent)
                        active: slot.k !== null && logic.isActive(slot.k)
                        enabled: !slot.k || slot.k.kind !== "micmute" || (logic.a !== null && logic.a.micOk)
                        onClicked: if (slot.k && !page.editing) logic.press(slot.k)
                        onHeld: page.editing = true
                    }

                    Rectangle {
                        visible: page.editing
                        anchors.fill: parent
                        radius: units.gu(2.2); color: slot.chosen ? "#22ffffff" : "#0affffff"
                        border.width: slot.chosen ? 3 : 1; border.color: Skin.accent
                        MouseArea {
                            anchors.fill: parent; preventStealing: true
                            property point from
                            property bool dragged: false
                            function target() {
                                return { p: slot.g.p, w: slot.g.w, h: slot.g.h,
                                         x: Math.max(0, Math.min(page.gridW - slot.g.w, Math.round((slot.x - page.gap) / (sheet.cw + page.gap)))),
                                         y: Math.max(0, Math.min(page.gridH - slot.g.h, Math.round((slot.y - page.gap) / (sheet.ch + page.gap)))) }
                            }
                            onPressed: { from = mapToItem(sheet, mouse.x, mouse.y); dragged = false }
                            onPositionChanged: {
                                var p = mapToItem(sheet, mouse.x, mouse.y)
                                if (!dragged && Math.abs(p.x - from.x) + Math.abs(p.y - from.y) < units.gu(1.2)) return
                                dragged = true; slot.busy = true
                                slot.dx = p.x - from.x; slot.dy = p.y - from.y
                                var r = target(); ghost.r = r; ghost.ok = page.arrange(slot.wid, r) !== null
                            }
                            onReleased: finish(true)
                            onCanceled: finish(false)
                            function finish(keep) {
                                var next = keep && ghost.r ? page.arrange(slot.wid, target()) : null
                                ghost.r = null; slot.busy = false; slot.dx = 0; slot.dy = 0
                                if (keep) page.selected = dragged || page.selected !== slot.wid ? slot.wid : ""
                                if (next) page.save(next)
                            }
                        }
                        Rectangle {
                            anchors { left: parent.left; top: parent.top; margins: units.gu(0.4) }
                            width: units.gu(3); height: width; radius: width / 2; color: Skin.bad
                            PLabel { anchors.centerIn: parent; text: "✕"; color: "white" }
                            MouseArea { anchors.fill: parent; anchors.margins: -units.gu(0.4); onClicked: page.remove(slot.wid) }
                        }
                        Rectangle {
                            anchors { right: parent.right; bottom: parent.bottom; margins: units.gu(0.4) }
                            width: units.gu(3.4); height: width; radius: width / 2; color: Skin.accent
                            PLabel { anchors.centerIn: parent; text: "⤡"; color: "#06080b"; textSize: Label.Large }
                            MouseArea {
                                anchors.fill: parent; anchors.margins: -units.gu(0.7); preventStealing: true
                                property point from
                                function target() {
                                    return { p: slot.g.p, x: slot.g.x, y: slot.g.y,
                                             w: Math.max(1, Math.min(page.gridW - slot.g.x, Math.round((slot.width + page.gap) / (sheet.cw + page.gap)))),
                                             h: Math.max(1, Math.min(page.gridH - slot.g.y, Math.round((slot.height + page.gap) / (sheet.ch + page.gap)))) }
                                }
                                onPressed: { from = mapToItem(sheet, mouse.x, mouse.y); slot.busy = true }
                                onPositionChanged: {
                                    var p = mapToItem(sheet, mouse.x, mouse.y)
                                    slot.dw = Math.max(-sheet.pw(slot.g.w) + sheet.cw * 0.6, p.x - from.x)
                                    slot.dh = Math.max(-sheet.ph(slot.g.h) + sheet.ch * 0.6, p.y - from.y)
                                    var r = target(); ghost.r = r; ghost.ok = page.arrange(slot.wid, r) !== null
                                }
                                onReleased: finish(true)
                                onCanceled: finish(false)
                                function finish(keep) {
                                    var next = keep && ghost.r ? page.arrange(slot.wid, target()) : null
                                    ghost.r = null; slot.busy = false; slot.dw = 0; slot.dh = 0
                                    page.selected = slot.wid
                                    if (next) page.save(next)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    Item {
        id: dots
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        height: units.gu(3.4)
        Row {
            anchors.centerIn: parent
            spacing: units.gu(0.8)
            Repeater {
                model: pages.visible && pages.count > 1 ? pages.count : 0
                delegate: Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: pages.currentIndex === index ? units.gu(2.2) : units.gu(0.9); height: units.gu(0.9); radius: height / 2
                    color: pages.currentIndex === index ? Skin.text : Skin.sub
                    Behavior on width { NumberAnimation { duration: 150 } }
                    MouseArea { anchors.fill: parent; anchors.margins: -units.gu(1); onClicked: pages.currentIndex = index }
                }
            }
        }
        Icon {
            visible: pages.visible && !page.editing
            anchors { right: parent.right; rightMargin: units.gu(1.5); verticalCenter: parent.verticalCenter }
            width: units.gu(2.4); height: width; name: "settings"; color: Skin.sub
            MouseArea { anchors.fill: parent; anchors.margins: -units.gu(1.2); onClicked: page.editing = true }
        }
        PLabel {
            visible: page.editing
            anchors { left: parent.left; leftMargin: units.gu(1.5); verticalCenter: parent.verticalCenter }
            text: page.hint !== "" ? page.hint : "Drag to move · ⤡ resize · tap for colour and page"
            color: page.hint !== "" ? Skin.warn : Skin.sub; textSize: Label.XSmall
        }
    }

    // buttons that were removed, to put back
    Rectangle {
        visible: page.editing && page.adding
        anchors { left: parent.left; right: parent.right; top: bar.bottom; margins: units.gu(1) }
        height: choices.height + units.gu(2); radius: units.gu(1.5)
        color: "#f2141820"; border.width: 1; border.color: Skin.cardBorder
        MouseArea { anchors.fill: parent }
        Flow {
            id: choices
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: units.gu(1) }
            spacing: units.gu(0.8)
            PLabel { visible: page.hidden.filter(function (h) { return page.byWid[h] }).length === 0; color: Skin.sub; text: "Every button is already on the deck. New ones come from deck.json on the PC." }
            Repeater {
                model: page.hidden.filter(function (h) { return page.byWid[h] })
                delegate: PButton { small: true; tone: "neutral"; text: logic.label(page.byWid[modelData]); onClicked: page.add(modelData) }
            }
        }
    }

    PairNote {
        visible: !page.link.ok
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: page.gap }
        link: page.link; onScanRequested: page.scanRequested()
    }
}
