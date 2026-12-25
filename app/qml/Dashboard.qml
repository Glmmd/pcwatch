import QtQuick 2.12
import Lomiri.Components 1.3
import "."

// Overview. Everything is shown at once: portrait = one column, landscape = three columns, and the
// whole layout is scaled down just enough to fit the screen height (scrolls only if it would get tiny).
Flickable {
    id: fl
    property var mon
    signal scanRequested()
    readonly property var s: mon.status

    readonly property real gap: units.gu(1.2)
    readonly property bool land: width > height
    readonly property int cols: land ? 3 : 1

    // `fit` is the scale factor (animated); `fitTarget` is what the layout needs right now
    property real fit: 1
    property real fitTarget: 1
    readonly property real minFit: 0.55   // shrink to one page, upright too
    readonly property real maxFit: 1.35   // grow to use the screen when the content is short
    readonly property int perRow: s && s.cores.length > 16 ? 16 : 8
    readonly property int maxTemps: 10   // older agents / LibreHardwareMonitor can send dozens
    Behavior on fit { NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }

    // layout is done in "logical" units: width / fit, then the whole block is scaled by fit
    readonly property real lw: width / fit
    readonly property real colW: Math.floor((lw - gap * (cols + 1)) / cols) - 1   // floor: rounding must never wrap a column onto a new row

    contentWidth: width
    contentHeight: Math.max(height, (grid.height + gap * 2) * fit)
    clip: true
    boundsBehavior: Flickable.StopAtBounds

    function refit() {
        if (width <= 0 || height <= 0) return
        var m
        if (cols === 1) m = colA.height + colB.height + colC.height + grid.spacing * 2
        else m = Math.max(colA.height, colB.height, colC.height)
        if (m <= 0) return
        var t = Math.max(minFit, Math.min(maxFit, (height - gap * 1.6) / (m + gap * 0.8)))
        if (t < fitTarget - 0.01 || t > fitTarget + 0.07) {
            fitTarget = t; fit = t
            if (fitLogs++ < 8) console.log("pcwatch fit: " + (land ? "landscape" : "portrait") + " scale=" + t.toFixed(2) + " content=" + (m / units.gu(1)).toFixed(0) + "gu screen=" + (height / units.gu(1)).toFixed(0) + "gu")
        }
    }
    property int fitLogs: 0
    Timer { id: refitTimer; interval: 60; onTriggered: fl.refit() }
    onWidthChanged: refitTimer.restart()
    onHeightChanged: refitTimer.restart()
    onColsChanged: refitTimer.restart()
    Connections { target: colA; onHeightChanged: refitTimer.restart() }
    Connections { target: colB; onHeightChanged: refitTimer.restart() }
    Connections { target: colC; onHeightChanged: refitTimer.restart() }
    Component.onCompleted: refitTimer.restart()

    // Values update in one step. Gliding numbers/bars/graphs after every refresh made the phone redraw the
    // whole screen ~25 times per refresh (30-60 ms a frame here): about 45% of a CPU core at a 1 s refresh.
    readonly property real cpuShown: s ? s.cpu : 0
    readonly property real memShown: s ? s.memPct : 0

    Flow {
        id: grid
        x: fl.gap * fl.fit; y: fl.gap * fl.fit
        width: fl.lw - fl.gap * 2
        spacing: fl.gap
        scale: fl.fit
        transformOrigin: Item.TopLeft

        // ---- column A: connection (+ PC battery) + processor ----
        Column {
            id: colA
            width: fl.colW; spacing: fl.gap

            Card {
                title: mon.online ? "Connected" : (mon.configured ? "Offline" : "Not paired")
                note: s ? mon.uptime(s.uptime) + " up" : ""
                Row {
                    spacing: units.gu(1)
                    Rectangle {
                        width: units.gu(1.4); height: width; radius: Skin.cyber ? 1 : width / 2
                        anchors.verticalCenter: parent.verticalCenter
                        color: mon.online ? Skin.ok : Skin.bad
                        // blinks once a second (a continuous fade re-rendered the whole window 60 times a second)
                        property bool dim: false
                        opacity: dim ? 0.4 : 1
                        Timer { interval: 1000; repeat: true; running: mon.online && mon.appActive; onTriggered: parent.dim = !parent.dim }
                    }
                    PLabel { text: s ? s.host : (mon.cfg.name !== "" ? mon.cfg.name : "No data yet"); textSize: Label.Large; color: Skin.text }
                }
                PLabel {
                    text: s ? s.os + "  -  " + mon.host + (mon.usb ? "  (USB cable)" : "")
                            : (mon.configured ? "Connecting to " + mon.cfg.host + "..." : "Scan the QR code shown by pcwatch-agent on your PC.")
                    color: Skin.sub; wrapMode: Text.Wrap; width: parent.width; textSize: Label.Small
                }
                Item {
                    visible: s !== null && s.battery >= 0
                    width: parent.width; height: batL.height
                    PLabel { id: batL; text: "Battery"; color: Skin.sub; anchors.verticalCenter: parent.verticalCenter }
                    PLabel {
                        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                        text: s ? s.battery + "%  ·  " + (s.charging ? "plugged in" : "on battery") : ""
                        color: s ? (s.charging ? Skin.ok : mon.levelColor(100 - s.battery, 70, 85)) : Skin.text
                    }
                }
                PLabel { visible: !mon.online && mon.error !== ""; text: mon.error; color: Skin.bad; width: parent.width; wrapMode: Text.Wrap }
                PButton { visible: !mon.online; text: "Scan QR to connect"; onClicked: fl.scanRequested() }
            }

            Card {
                visible: s !== null
                title: "Processor"
                note: s ? s.cores.length + " threads" : ""
                PLabel { text: Math.round(fl.cpuShown) + "%"; textSize: Label.XLarge; color: mon.levelColor(fl.cpuShown, 60, 85) }
                Bar { fraction: fl.cpuShown / 100; barColor: mon.levelColor(fl.cpuShown, 60, 85) }
                Sparkline { width: parent.width; height: units.gu(4.5); values: mon.hist.cpu; tick: mon.histTick; glide: 0; lineColor: Skin.accent }
                Flow {
                    width: parent.width; spacing: units.gu(0.4)
                    Repeater {
                        model: s ? s.cores.length : 0     // a count, not the array: bars are kept and only their values change
                        delegate: Rectangle {
                            readonly property real v: fl.s && index < fl.s.cores.length ? fl.s.cores[index] : 0
                            width: Math.floor((parent.width - units.gu(0.4) * (fl.perRow - 1)) / fl.perRow - 0.5);  // floor: rounding must never push the last bar onto a new row
                             height: units.gu(1.7); radius: Skin.cyber ? 1 : 3; color: Skin.track
                            Rectangle {
                                anchors.bottom: parent.bottom; width: parent.width; radius: parent.radius
                                height: Math.max(2, parent.height * Math.min(1, parent.v / 100))
                                color: mon.levelColor(parent.v, 60, 85)
                                // no animation here: 16-32 bars animating together kept the screen redrawing
                            }
                        }
                    }
                }
            }
        }

        // ---- column B: memory + network ----
        Column {
            id: colB
            width: fl.colW; spacing: fl.gap

            Card {
                visible: s !== null
                title: "Memory"
                note: s ? mon.bytes(s.memUsed) + " / " + mon.bytes(s.memTotal) : ""
                PLabel { text: Math.round(fl.memShown) + "%"; textSize: Label.XLarge; color: mon.levelColor(fl.memShown, 70, 88) }
                Bar { fraction: fl.memShown / 100; barColor: mon.levelColor(fl.memShown, 70, 88) }
                Sparkline { width: parent.width; height: units.gu(4); values: mon.hist.mem; tick: mon.histTick; glide: 0; lineColor: Skin.accent2 }
                PLabel { visible: s && s.swapTotal > 0; text: s ? "Swap " + mon.bytes(s.swapUsed) + " / " + mon.bytes(s.swapTotal) : ""; color: Skin.sub; textSize: Label.Small }
            }

            Card {
                visible: s !== null
                title: "Network"
                Item {
                    width: parent.width; height: nl.height
                    PLabel { id: nl; text: "Down  " + (s ? mon.rate(s.netRx) : "-"); color: Skin.ok }
                    PLabel { anchors.right: parent.right; text: "Up  " + (s ? mon.rate(s.netTx) : "-"); color: Skin.accent }
                }
                Sparkline { width: parent.width; height: units.gu(3.5); values: mon.hist.rx; tick: mon.histTick; maxValue: 0; glide: 0; lineColor: Skin.ok }
            }

        }

        // ---- column C: cooling + storage ----
        Column {
            id: colC
            width: fl.colW; spacing: fl.gap

            // CPU / GPU / board, each with the fan that cools it (new agents send `cooling`)
            Card {
                id: coolCard
                readonly property bool fresh: s !== null && s.cooling !== undefined
                readonly property var rows: fresh ? s.cooling : []
                readonly property bool anyFan: { for (var i = 0; i < rows.length; i++) if (rows[i].rpm >= 0) return true; return false }
                visible: fresh && rows.length > 0
                title: "Cooling"
                Repeater {
                    model: coolCard.rows.length
                    delegate: Item {
                        readonly property var d: index < coolCard.rows.length ? coolCard.rows[index] : null
                        width: parent.width; height: units.gu(4.2)
                        PLabel {
                            anchors.verticalCenter: parent.verticalCenter
                            text: d ? d.name : ""; textSize: Label.Large; color: Skin.text
                        }
                        Column {
                            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                            PLabel {
                                anchors.right: parent.right
                                textSize: Label.Large
                                text: !d ? "" : d.c >= 0 ? Math.round(d.c) + "°C" : (d.state ? d.state : "-")
                                color: d && d.c >= 0 ? mon.levelColor(d.c, 70, 85) : Skin.sub
                            }
                            PLabel {
                                anchors.right: parent.right
                                visible: d !== null && d.rpm >= 0
                                text: d ? (d.rpm === 0 ? "fan off" : "fan " + d.rpm + " RPM") : ""
                                textSize: Label.Small; color: Skin.sub
                            }
                        }
                    }
                }
            }

            // older agents: the raw temperature and fan lists
            Card {
                visible: s !== null && !coolCard.fresh
                title: "Temperatures"
                note: s && s.temps.length ? Math.round(maxTemp()) + "°C max" : ""
                function maxTemp() { var m = 0; if (s) for (var i = 0; i < s.temps.length; i++) m = Math.max(m, s.temps[i].c); return m }
                Repeater {
                    model: s ? Math.min(s.temps.length, fl.maxTemps) : 0
                    delegate: Item {
                        readonly property var d: fl.s && index < fl.s.temps.length ? fl.s.temps[index] : null
                        width: parent.width; height: units.gu(2.3)
                        PLabel { text: d ? d.name : ""; color: Skin.text; elide: Text.ElideRight; width: parent.width - units.gu(8); textSize: Label.Small; anchors.verticalCenter: parent.verticalCenter }
                        PLabel { anchors { right: parent.right; verticalCenter: parent.verticalCenter } text: d ? Math.round(d.c) + "°C" : ""; color: mon.levelColor(d ? d.c : 0, 70, 85) }
                    }
                }
                PLabel {
                    visible: s && s.temps.length > fl.maxTemps
                    text: s ? "+" + (s.temps.length - fl.maxTemps) + " more sensors" : ""
                    color: Skin.sub; textSize: Label.XSmall
                }
                PLabel {
                    visible: s && s.temps.length === 0
                    width: parent.width; wrapMode: Text.Wrap; color: Skin.sub; textSize: Label.Small
                    text: "No temperature data from this PC. On Windows, run LibreHardwareMonitor with Options > Remote Web Server enabled."
                }
                PLabel {
                    visible: s && s.sensors.indexOf("ACPI") >= 0
                    width: parent.width; wrapMode: Text.Wrap; color: Skin.sub; textSize: Label.XSmall
                    text: "The ACPI value is a board sensor, not the CPU. For CPU temperature and fans: run LibreHardwareMonitor (as admin) with Remote Web Server on."
                }
            }

            Card {
                visible: s !== null && !coolCard.fresh && s.fans.length > 0
                title: "Fans"
                Repeater {
                    model: s ? s.fans.length : 0
                    delegate: Item {
                        readonly property var d: fl.s && index < fl.s.fans.length ? fl.s.fans[index] : null
                        width: parent.width; height: units.gu(2.3)
                        PLabel { text: d ? d.name : ""; color: Skin.text; elide: Text.ElideRight; width: parent.width - units.gu(9); textSize: Label.Small; anchors.verticalCenter: parent.verticalCenter }
                        PLabel { anchors { right: parent.right; verticalCenter: parent.verticalCenter } text: d ? (d.rpm === 0 ? "idle" : d.rpm + " RPM") : ""; color: d && d.rpm === 0 ? Skin.sub : Skin.ok }
                    }
                }
            }

            Card {
                visible: s !== null && s.disks.length > 0
                title: "Storage"
                Repeater {
                    model: s ? s.disks.length : 0
                    delegate: Column {
                        readonly property var d: fl.s && index < fl.s.disks.length ? fl.s.disks[index] : null
                        width: parent.width; spacing: units.gu(0.5)
                        Item {
                            width: parent.width; height: dl.height
                            PLabel { id: dl; text: d ? d.mount : ""; color: Skin.text; textSize: Label.Small; elide: Text.ElideMiddle; width: parent.width - units.gu(16) }
                            PLabel { anchors.right: parent.right; text: d ? mon.bytes(d.used) + " / " + mon.bytes(d.total) : ""; color: Skin.sub; textSize: Label.Small }
                        }
                        Bar { fraction: d ? d.percent / 100 : 0; barColor: mon.levelColor(d ? d.percent : 0, 80, 92) }
                    }
                }
            }
        }
    }
}
