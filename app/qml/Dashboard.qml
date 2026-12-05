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
    readonly property real minFit: 0.6
    readonly property int perRow: s && s.cores.length > 16 ? 16 : 8
    Behavior on fit { NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }

    // layout is done in "logical" units: width / fit, then the whole block is scaled by fit
    readonly property real lw: width / fit
    readonly property real colW: (lw - gap * (cols + 1)) / cols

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
        var t = Math.max(minFit, Math.min(1, (height - gap * 1.6) / (m + gap * 0.8)))
        if (Math.abs(t - fitTarget) > 0.01) {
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

    // smooth numbers
    property real cpuShown: s ? s.cpu : 0
    property real memShown: s ? s.memPct : 0
    Behavior on cpuShown { NumberAnimation { duration: 700; easing.type: Easing.OutCubic } }
    Behavior on memShown { NumberAnimation { duration: 700; easing.type: Easing.OutCubic } }

    Flow {
        id: grid
        x: fl.gap * fl.fit; y: fl.gap * fl.fit
        width: fl.lw - fl.gap * 2
        spacing: fl.gap
        scale: fl.fit
        transformOrigin: Item.TopLeft

        // ---- column A: connection + processor ----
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
                        SequentialAnimation on opacity {
                            loops: Animation.Infinite; running: mon.online
                            NumberAnimation { to: 0.35; duration: 900; easing.type: Easing.InOutSine }
                            NumberAnimation { to: 1.0; duration: 900; easing.type: Easing.InOutSine }
                        }
                    }
                    PLabel { text: s ? s.host : (mon.cfg.name !== "" ? mon.cfg.name : "No data yet"); textSize: Label.Large; color: Skin.text }
                }
                PLabel {
                    text: s ? s.os + "  -  " + mon.cfg.host
                            : (mon.configured ? "Connecting to " + mon.cfg.host + "..." : "Scan the QR code shown by pcwatch-agent on your PC.")
                    color: Skin.sub; wrapMode: Text.Wrap; width: parent.width; textSize: Label.Small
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
                Sparkline { width: parent.width; height: units.gu(4.5); values: mon.hist.cpu; tick: mon.histTick; glide: Math.max(300, mon.cfg.interval * 800); lineColor: Skin.accent }
                Flow {
                    width: parent.width; spacing: units.gu(0.4)
                    Repeater {
                        model: s ? s.cores : []
                        delegate: Rectangle {
                            width: (parent.width - units.gu(0.4) * (fl.perRow - 1)) / fl.perRow; height: units.gu(1.7); radius: Skin.cyber ? 1 : 3; color: Skin.track
                            Rectangle {
                                anchors.bottom: parent.bottom; width: parent.width; radius: parent.radius
                                height: Math.max(2, parent.height * Math.min(1, modelData / 100))
                                color: mon.levelColor(modelData, 60, 85)
                                Behavior on height { NumberAnimation { duration: 600; easing.type: Easing.OutCubic } }
                            }
                        }
                    }
                }
            }
        }

        // ---- column B: memory + network + battery ----
        Column {
            id: colB
            width: fl.colW; spacing: fl.gap

            Card {
                visible: s !== null
                title: "Memory"
                note: s ? mon.bytes(s.memUsed) + " / " + mon.bytes(s.memTotal) : ""
                PLabel { text: Math.round(fl.memShown) + "%"; textSize: Label.XLarge; color: mon.levelColor(fl.memShown, 70, 88) }
                Bar { fraction: fl.memShown / 100; barColor: mon.levelColor(fl.memShown, 70, 88) }
                Sparkline { width: parent.width; height: units.gu(4); values: mon.hist.mem; tick: mon.histTick; glide: Math.max(300, mon.cfg.interval * 800); lineColor: Skin.accent2 }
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
                Sparkline { width: parent.width; height: units.gu(3.5); values: mon.hist.rx; tick: mon.histTick; maxValue: 0; glide: Math.max(300, mon.cfg.interval * 800); lineColor: Skin.ok }
            }

            Card {
                visible: s !== null && s.battery >= 0
                title: "PC battery"
                note: s ? (s.charging ? "charging" : "on battery") : ""
                PLabel { text: s ? s.battery + "%" : ""; textSize: Label.Large; color: s ? mon.levelColor(100 - s.battery, 70, 85) : "white" }
                Bar { fraction: s ? s.battery / 100 : 0; barColor: s ? mon.levelColor(100 - s.battery, 70, 85) : Skin.ok }
            }
        }

        // ---- column C: temperatures + fans + storage ----
        Column {
            id: colC
            width: fl.colW; spacing: fl.gap

            Card {
                visible: s !== null
                title: "Temperatures"
                note: s && s.temps.length ? Math.round(maxTemp()) + "°C max" : ""
                function maxTemp() { var m = 0; if (s) for (var i = 0; i < s.temps.length; i++) m = Math.max(m, s.temps[i].c); return m }
                Repeater {
                    model: s ? s.temps : []
                    delegate: Item {
                        width: parent.width; height: units.gu(2.3)
                        PLabel { text: modelData.name; color: Skin.text; elide: Text.ElideRight; width: parent.width - units.gu(8); textSize: Label.Small; anchors.verticalCenter: parent.verticalCenter }
                        PLabel { anchors { right: parent.right; verticalCenter: parent.verticalCenter } text: Math.round(modelData.c) + "°C"; color: mon.levelColor(modelData.c, 70, 85) }
                    }
                }
                PLabel {
                    visible: s && s.temps.length === 0
                    width: parent.width; wrapMode: Text.Wrap; color: Skin.sub; textSize: Label.Small
                    text: "No temperature data from this PC. On Windows, run LibreHardwareMonitor with Options > Remote Web Server enabled."
                }
                PLabel {
                    visible: s && s.sensors === "nvidia-smi+ACPI"
                    width: parent.width; wrapMode: Text.Wrap; color: Skin.sub; textSize: Label.XSmall
                    text: "CPU temperature and fans: run LibreHardwareMonitor (as admin) with Remote Web Server on."
                }
            }

            Card {
                visible: s !== null && s.fans.length > 0
                title: "Fans"
                Repeater {
                    model: s ? s.fans : []
                    delegate: Item {
                        width: parent.width; height: units.gu(2.3)
                        PLabel { text: modelData.name; color: Skin.text; elide: Text.ElideRight; width: parent.width - units.gu(9); textSize: Label.Small; anchors.verticalCenter: parent.verticalCenter }
                        PLabel { anchors { right: parent.right; verticalCenter: parent.verticalCenter } text: modelData.rpm + " RPM"; color: modelData.rpm === 0 ? Skin.warn : Skin.ok }
                    }
                }
            }

            Card {
                visible: s !== null && s.disks.length > 0
                title: "Storage"
                Repeater {
                    model: s ? s.disks : []
                    delegate: Column {
                        width: parent.width; spacing: units.gu(0.5)
                        Item {
                            width: parent.width; height: dl.height
                            PLabel { id: dl; text: modelData.mount; color: Skin.text; textSize: Label.Small }
                            PLabel { anchors.right: parent.right; text: mon.bytes(modelData.used) + " / " + mon.bytes(modelData.total); color: Skin.sub; textSize: Label.Small }
                        }
                        Bar { fraction: modelData.percent / 100; barColor: mon.levelColor(modelData.percent, 80, 92) }
                    }
                }
            }
        }
    }
}
