import QtQuick 2.12
import Lomiri.Components 1.3
import "."

MainView {
    id: root
    applicationName: "pcwatch.mojito"
    automaticOrientation: true
    width: units.gu(45)
    height: units.gu(80)
    backgroundColor: Skin.bg0

    // landscape: tab bar becomes a rail on the left so the content gets the full height
    readonly property bool wide: width > height
    property bool scanning: false
    property int tab: 0   // 0 overview, 1 programs, 2 alerts, 3 settings
    readonly property var titles: ["PC Watch", "Busiest programs", "Alerts", "Settings"]
    readonly property real railW: units.gu(9.5)
    readonly property real barH: units.gu(7.5)

    Component.onCompleted: {
        theme.name = "Lomiri.Components.Themes.SuruDark"
        if (!mon.configured) scanning = true   // first run: go straight to the QR scanner
    }

    Monitor { id: mon }

    Page {
        anchors.fill: parent
        header: PageHeader {
            id: hdr
            title: root.titles[root.tab] + (root.tab === 0 && mon.cfg.name !== "" ? "  -  " + mon.cfg.name : "")
            StyleHints { backgroundColor: Skin.bg0; foregroundColor: Skin.text; dividerColor: Skin.cardBorder }
            trailingActionBar.actions: [
                Action {
                    iconName: mon.online ? "network-wifi-symbolic" : "dialog-warning-symbolic"
                    text: mon.online ? "Connected" : "Offline"
                    onTriggered: mon.poll()
                }
            ]
        }

        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                GradientStop { position: 0.0; color: Skin.bg0 }
                GradientStop { position: 1.0; color: Skin.bg1 }
            }
        }

        // alert banner
        Rectangle {
            id: banner
            z: 10
            anchors { left: content.left; right: content.right; top: hdr.bottom; margins: units.gu(1) }
            height: bl.height + units.gu(2)
            radius: units.gu(1.2)
            border.width: 1; border.color: "#fca5a5"
            gradient: Gradient {
                GradientStop { position: 0.0; color: "#b91c1c" }
                GradientStop { position: 1.0; color: "#7f1d1d" }
            }
            opacity: mon.banner !== "" ? 1 : 0
            visible: opacity > 0
            transform: Translate { y: mon.banner !== "" ? 0 : -banner.height; Behavior on y { NumberAnimation { duration: 320; easing.type: Easing.OutBack } } }
            Behavior on opacity { NumberAnimation { duration: 220 } }
            PLabel {
                id: bl
                anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; margins: units.gu(1.2) }
                text: mon.banner; color: "white"; wrapMode: Text.Wrap
            }
            MouseArea { anchors.fill: parent; onClicked: mon.banner = "" }
        }

        Item {
            id: content
            anchors {
                top: hdr.bottom
                left: root.wide ? rail.right : parent.left
                right: parent.right
                bottom: root.wide ? parent.bottom : bar.top
            }

            // pages cross-fade and drift in slightly
            PageHost { shown: root.tab === 0; Dashboard { anchors.fill: parent; mon: mon; onScanRequested: root.scanning = true } }
            PageHost { shown: root.tab === 1; Programs { anchors.fill: parent; mon: mon; active: root.tab === 1 } }
            PageHost { shown: root.tab === 2; AlertsPage { anchors.fill: parent; mon: mon } }
            PageHost { shown: root.tab === 3; SettingsPage { anchors.fill: parent; mon: mon; onScanRequested: root.scanning = true } }
        }

        // ---- navigation: bottom bar (portrait) / left rail (landscape) ----
        Rectangle {
            id: rail
            visible: root.wide
            anchors { left: parent.left; top: hdr.bottom; bottom: parent.bottom }
            width: root.wide ? root.railW : 0
            color: Skin.bar
            border.width: 1; border.color: Skin.cardBorder
        }
        Rectangle {
            id: bar
            visible: !root.wide
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
            height: root.wide ? 0 : root.barH
            color: Skin.bar
            border.width: 1; border.color: Skin.cardBorder
        }

        Item {
            id: nav
            anchors.fill: root.wide ? rail : bar
            readonly property real cellW: root.wide ? width : width / 4
            readonly property real cellH: root.wide ? height / 4 : height

            // sliding highlight under the active tab
            Rectangle {
                id: pill
                x: root.wide ? units.gu(0.8) : nav.cellW * root.tab + units.gu(0.8)
                y: root.wide ? nav.cellH * root.tab + units.gu(0.6) : units.gu(0.8)
                width: nav.cellW - units.gu(1.6)
                height: nav.cellH - (root.wide ? units.gu(1.2) : units.gu(1.6))
                radius: Skin.cyber ? units.gu(0.6) : Skin.flat ? units.gu(1) : height / 2.6
                border.width: Skin.flat ? 0 : 1
                border.color: Skin.cyber ? Skin.accent : Qt.rgba(1, 1, 1, 0.35)
                readonly property real a0: Skin.cyber ? 0.10 : Skin.flat ? 0.28 : 0.55
                readonly property real a1: Skin.cyber ? 0.10 : Skin.flat ? 0.28 : 0.30
                gradient: Gradient {
                    GradientStop { position: 0.0; color: Qt.rgba(Skin.accent.r, Skin.accent.g, Skin.accent.b, pill.a0) }
                    GradientStop { position: 0.5; color: Qt.rgba(Skin.accent.r, Skin.accent.g, Skin.accent.b, pill.a1) }
                    GradientStop { position: 1.0; color: Qt.rgba(Skin.accent.r, Skin.accent.g, Skin.accent.b, Skin.cyber ? 0.10 : 0.20) }
                }
                Behavior on x { NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }
                Behavior on y { NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }
                Rectangle {
                    visible: Skin.glossy || Skin.glass
                    anchors { left: parent.left; right: parent.right; top: parent.top; margins: 1 }
                    height: parent.height * 0.45; radius: parent.radius
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, 0.35) }
                        GradientStop { position: 1.0; color: "transparent" }
                    }
                }
            }

            Repeater {
                model: [
                    { label: "Overview", icon: "view-grid-symbolic" },
                    { label: "Programs", icon: "view-list-symbolic" },
                    { label: "Alerts", icon: "dialog-warning-symbolic" },
                    { label: "Settings", icon: "settings" }
                ]
                delegate: Item {
                    x: root.wide ? 0 : nav.cellW * index
                    y: root.wide ? nav.cellH * index : 0
                    width: nav.cellW; height: nav.cellH
                    readonly property bool sel: root.tab === index
                    Column {
                        anchors.centerIn: parent
                        spacing: units.gu(0.3)
                        Icon {
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: units.gu(2.6); height: width
                            name: modelData.icon
                            color: sel ? Skin.accent2 : Skin.sub
                            scale: sel ? 1.12 : 1
                            Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.OutBack } }
                            Behavior on color { ColorAnimation { duration: 200 } }
                        }
                        PLabel {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: modelData.label; textSize: Label.XSmall
                            color: sel ? Skin.text : Skin.sub
                            Behavior on color { ColorAnimation { duration: 200 } }
                        }
                    }
                    // pulsing dot on Alerts while something is wrong
                    Rectangle {
                        visible: index === 2 && mon.activeCount > 0
                        width: units.gu(1.2); height: width; radius: width / 2; color: Skin.bad
                        anchors { top: parent.top; topMargin: units.gu(1); horizontalCenter: parent.horizontalCenter; horizontalCenterOffset: units.gu(2) }
                        SequentialAnimation on opacity {
                            loops: Animation.Infinite; running: parent.visible
                            NumberAnimation { to: 0.35; duration: 700; easing.type: Easing.InOutSine }
                            NumberAnimation { to: 1.0; duration: 700; easing.type: Easing.InOutSine }
                        }
                    }
                    MouseArea { anchors.fill: parent; onClicked: root.tab = index }
                }
            }
        }

        ScanPage {
            id: scanner
            anchors.fill: parent
            z: 30
            mon: mon
            opacity: root.scanning ? 1 : 0
            visible: opacity > 0.01
            Behavior on opacity { NumberAnimation { duration: 220 } }
            onClosed: { root.scanning = false; if (manual) root.tab = 3 }
        }
    }
}
