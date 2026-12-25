import QtQuick 2.12
import Lomiri.Components 1.3
import "."

// Home server (CasaOS) overview. Like the Overview tab, everything is shown at once: portrait = one column,
// landscape = three columns, and the whole layout is scaled down just enough to fit the screen height.
// The apps are a single summary card; tapping it opens the full list.
Item {
    id: page
    property var mon
    property var casa
    signal settingsRequested()
    readonly property var u: casa.util
    property bool appsOpen: false

    Flickable {
        id: fl
        anchors.fill: parent

        readonly property real gap: units.gu(1.2)
        readonly property bool land: width > height
        readonly property int cols: land ? 3 : 1

        // `fit` is the scale factor (animated); `fitTarget` is what the layout needs right now
        property real fit: 1
        property real fitTarget: 1
        readonly property real minFit: 0.6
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
            var t = Math.max(minFit, Math.min(1, (height - gap * 1.6) / (m + gap * 0.8)))
            if (t < fitTarget - 0.01 || t > fitTarget + 0.07) { fitTarget = t; fit = t }
        }
        Timer { id: refitTimer; interval: 60; onTriggered: fl.refit() }
        onWidthChanged: refitTimer.restart()
        onHeightChanged: refitTimer.restart()
        onColsChanged: refitTimer.restart()
        Connections { target: colA; onHeightChanged: refitTimer.restart() }
        Connections { target: colB; onHeightChanged: refitTimer.restart() }
        Connections { target: colC; onHeightChanged: refitTimer.restart() }
        Component.onCompleted: refitTimer.restart()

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
                    title: casa.online ? "Connected" : (casa.configured ? "Offline" : "Not set up")
                    note: casa.version !== "" ? "CasaOS " + casa.version : ""
                    Row {
                        spacing: units.gu(1)
                        Rectangle {
                            width: units.gu(1.4); height: width; radius: Skin.cyber ? 1 : width / 2
                            anchors.verticalCenter: parent.verticalCenter
                            color: casa.online ? Skin.ok : Skin.bad
                            property bool dim: false
                            opacity: dim ? 0.4 : 1
                            Timer { interval: 1000; repeat: true; running: casa.online && mon.appActive; onTriggered: parent.dim = !parent.dim }
                        }
                        PLabel { text: casa.configured ? casa.cfg.casaHost.replace(/^https?:\/\//i, "") : "No server yet"; textSize: Label.Large; color: Skin.text }
                    }
                    PLabel {
                        visible: casa.model !== ""
                        text: casa.model; color: Skin.sub; wrapMode: Text.Wrap; width: parent.width; textSize: Label.Small
                    }
                    PLabel {
                        visible: !casa.configured
                        text: "Enter your CasaOS address and login in Settings."
                        color: Skin.sub; wrapMode: Text.Wrap; width: parent.width; textSize: Label.Small
                    }
                    PLabel { visible: casa.configured && !casa.online && casa.error !== ""; text: casa.error; color: Skin.bad; width: parent.width; wrapMode: Text.Wrap }
                    PButton { visible: !casa.configured || (!casa.online && casa.error === "Wrong username or password"); text: "Open settings"; onClicked: page.settingsRequested() }
                }

                Card {
                    visible: u !== null
                    title: "Processor"
                    note: u ? u.cpu.num + " cores" : ""
                    PLabel { text: u ? Math.round(u.cpu.percent) + "%" : ""; textSize: Label.XLarge; color: u ? mon.levelColor(u.cpu.percent, 60, 85) : Skin.text }
                    Bar { fraction: u ? u.cpu.percent / 100 : 0; barColor: u ? mon.levelColor(u.cpu.percent, 60, 85) : Skin.ok }
                    Sparkline { width: parent.width; height: units.gu(4.5); values: casa.hist.cpu; tick: casa.histTick; glide: 0; lineColor: Skin.accent }
                    Item {
                        visible: u && u.cpu.temperature > 0
                        width: parent.width; height: tl.height
                        PLabel { id: tl; text: "Temperature"; color: Skin.sub; textSize: Label.Small }
                        PLabel { anchors.right: parent.right; text: u ? Math.round(u.cpu.temperature) + "°C" : ""; color: u ? mon.levelColor(u.cpu.temperature, 70, 85) : Skin.text }
                    }
                }
            }

            // ---- column B: memory + network ----
            Column {
                id: colB
                width: fl.colW; spacing: fl.gap

                Card {
                    visible: u !== null
                    title: "Memory"
                    note: u ? mon.bytes(u.mem.used) + " / " + mon.bytes(u.mem.total) : ""
                    PLabel { text: u ? Math.round(u.mem.usedPercent) + "%" : ""; textSize: Label.XLarge; color: u ? mon.levelColor(u.mem.usedPercent, 70, 88) : Skin.text }
                    Bar { fraction: u ? u.mem.usedPercent / 100 : 0; barColor: u ? mon.levelColor(u.mem.usedPercent, 70, 88) : Skin.ok }
                    Sparkline { width: parent.width; height: units.gu(4); values: casa.hist.mem; tick: casa.histTick; glide: 0; lineColor: Skin.accent2 }
                }

                Card {
                    visible: u !== null
                    title: "Network"
                    Item {
                        width: parent.width; height: nl.height
                        PLabel { id: nl; text: "Down  " + mon.rate(casa.netRx); color: Skin.ok }
                        PLabel { anchors.right: parent.right; text: "Up  " + mon.rate(casa.netTx); color: Skin.accent }
                    }
                    Sparkline { width: parent.width; height: units.gu(3.5); values: casa.hist.rx; tick: casa.histTick; maxValue: 0; glide: 0; lineColor: Skin.ok }
                }
            }

            // ---- column C: storage + apps summary ----
            Column {
                id: colC
                width: fl.colW; spacing: fl.gap

                Card {
                    visible: casa.volumes.length > 0
                    title: "Storage"
                    note: casa.volumes.length + (casa.volumes.length === 1 ? " drive" : " drives")
                    Repeater {
                        model: casa.volumes.length
                        delegate: Column {
                            readonly property var modelData: index < casa.volumes.length ? casa.volumes[index] : ({ name: "", used: 0, size: 1 })
                            width: parent.width; spacing: units.gu(0.4)
                            readonly property real pct: modelData.size > 0 ? modelData.used * 100 / modelData.size : 0
                            Item {
                                width: parent.width; height: vn.height
                                PLabel { id: vn; text: modelData.name; color: Skin.text; elide: Text.ElideRight; width: parent.width - units.gu(8); textSize: Label.Small }
                                PLabel { anchors.right: parent.right; text: Math.round(pct) + "%"; color: mon.levelColor(pct, 75, 90) }
                            }
                            Bar { fraction: pct / 100; barColor: mon.levelColor(pct, 75, 90) }
                            PLabel { text: mon.bytes(modelData.used) + " used of " + mon.bytes(modelData.size); color: Skin.sub; textSize: Label.XSmall }
                        }
                    }
                }

                // apps: one tappable summary, the list opens in a panel
                Item {
                    visible: casa.apps.length > 0
                    width: parent.width; height: appsCard.height
                    Card {
                        id: appsCard
                        title: "Apps"
                        note: casa.appsRunning + " of " + casa.apps.length + " running"
                        Flow {
                            width: parent.width; spacing: units.gu(0.5)
                            Repeater {
                                model: casa.apps.length
                                delegate: Rectangle {
                                    readonly property var modelData: index < casa.apps.length ? casa.apps[index] : ({ running: false })
                                    width: units.gu(1.3); height: width; radius: width / 2
                                    color: modelData.running ? Skin.ok : Skin.track
                                    border.width: modelData.running ? 0 : 1; border.color: Skin.sub
                                }
                            }
                        }
                        PLabel { text: "Tap to see all apps"; color: Skin.accent; textSize: Label.Small }
                    }
                    MouseArea { anchors.fill: parent; onClicked: page.appsOpen = true }
                }
            }
        }
    }

    // ---- full apps list ----
    Rectangle {
        id: appsPanel
        anchors.fill: parent
        z: 5
        color: Qt.rgba(0, 0, 0, 0.72)
        opacity: page.appsOpen ? 1 : 0
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: 200 } }
        MouseArea { anchors.fill: parent; onClicked: page.appsOpen = false }
        // swallows taps on the panel itself so only the dark area around it closes it
        MouseArea { x: panelCard.x; y: panelCard.y; width: panelCard.width; height: panelCard.height }

        Card {
            id: panelCard
            width: Math.min(parent.width - units.gu(2.4), units.gu(50))
            anchors.horizontalCenter: parent.horizontalCenter
            y: units.gu(1.2)
            title: "Apps"
            note: casa.appsRunning + " of " + casa.apps.length + " running"
            // keep the list inside the panel: its height is whatever is left on screen
            readonly property real listMax: appsPanel.height - units.gu(1.2) * 2 - units.gu(12)

            ListView {
                id: appList
                width: parent.width
                height: Math.max(units.gu(6), Math.min(contentHeight, panelCard.listMax))
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                model: casa.apps.length
                delegate: Item {
                    readonly property var modelData: index < casa.apps.length ? casa.apps[index] : ({ name: "", running: false, status: "" })
                    width: appList.width; height: units.gu(3.4)
                    Rectangle {
                        id: dot
                        width: units.gu(1.2); height: width; radius: width / 2
                        anchors.verticalCenter: parent.verticalCenter
                        color: modelData.running ? Skin.ok : Skin.track
                        border.width: modelData.running ? 0 : 1; border.color: Skin.sub
                    }
                    PLabel {
                        anchors { left: dot.right; leftMargin: units.gu(1.2); right: stt.left; rightMargin: units.gu(1); verticalCenter: parent.verticalCenter }
                        text: modelData.name; elide: Text.ElideRight
                        color: modelData.running ? Skin.text : Skin.sub
                    }
                    PLabel {
                        id: stt
                        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                        text: modelData.running ? "running" : (modelData.status === "exited" ? "stopped" : modelData.status)
                        textSize: Label.Small; color: modelData.running ? Skin.ok : Skin.warn
                    }
                }
            }
            PButton { text: "Close"; onClicked: page.appsOpen = false }
        }
    }
}
