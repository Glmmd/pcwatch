import QtQuick 2.12
import QtQuick.Window 2.2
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
    readonly property bool wide: page.width > page.height
    property bool scanning: false
    property int tab: 0   // 0 home, 1 overview, 2 deck, 3 more
    property string sub: ""   // page opened from More: today | server | programs | alerts | settings
    readonly property var titles: ["Home", "Overview", "Control deck", "More"]
    readonly property var subTitles: ({ notifs: "PC notifications", mixer: "App volumes", today: "Today", server: "Home server", programs: "Busiest programs", alerts: "Alerts", settings: "Settings" })
    readonly property int tabCount: 4
    readonly property real railW: units.gu(9.5)
    readonly property real barH: units.gu(7.5)

    Component.onCompleted: {
        theme.name = "Lomiri.Components.Themes.SuruDark"
        if (!mon.configured) scanning = true   // first run: go straight to the QR scanner
    }

    Monitor { id: mon }

    // full screen hides the top bar; a swipe down from the top edge still opens the phone's menus
    function applyScreen() {
        var w = root.Window.window
        if (w) w.visibility = mon.cfg.fullScreen ? Window.FullScreen : Window.AutomaticVisibility
    }
    // after a moment: qmlscene shows the window only once the app has loaded, which would undo it
    Timer { interval: 300; running: true; onTriggered: root.applyScreen() }
    Connections { target: mon.cfg; onFullScreenChanged: root.applyScreen() }
    Casa { id: casa; mon: mon; active: (root.tab === 3 && root.sub === "server") || (root.tab === 1 && root.ovServer) || (root.tab === 0 && (mon.cfg.layoutL + mon.cfg.layoutP + mon.cfg.home).indexOf("server") >= 0) }
    Weather { id: weather; mon: mon }
    Tools { id: tools; mon: mon; link: link }
    Link { id: link; mon: mon }
    HomeAssistant { id: ha; mon: mon }
    Binding { target: Sfx; property: "on"; value: mon.cfg.sounds }
    Binding { target: Sfx; property: "taps"; value: mon.cfg.tapSounds }

    property bool ovServer: false   // Overview switch: false = PC (default), true = home server
    function open(page) { tab = 3; sub = page }
    // Home and Deck use the whole screen, like a desk panel
    readonly property bool full: tab === 0 || tab === 2

    Page {
        id: page
        anchors.fill: parent
        header: PageHeader {
            id: hdr
            visible: !root.full
            title: root.tab === 3 && root.sub !== "" ? root.subTitles[root.sub] : root.titles[root.tab] + (root.tab === 1 && !root.ovServer && mon.cfg.name !== "" ? "  -  " + mon.cfg.name : "")
            leadingActionBar.actions: root.tab === 3 && root.sub !== "" ? [backAction] : []
            Action { id: backAction; iconName: "back"; text: "Back"; onTriggered: root.sub = "" }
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
            // keeps its words while it fades out, so it does not collapse into an empty red strip
            property string last: ""
            Connections { target: mon; onBannerChanged: if (mon.banner !== "") banner.last = mon.banner }
            z: 10
            anchors { left: content.left; right: content.right; top: hdr.bottom; margins: units.gu(1) }
            anchors.topMargin: root.full ? -hdr.height + units.gu(1) : units.gu(1)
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
                text: mon.banner !== "" ? mon.banner : banner.last; color: "white"; wrapMode: Text.Wrap
            }
            MouseArea { anchors.fill: parent; onClicked: mon.banner = "" }
        }

        Item {
            id: content
            anchors {
                top: root.full ? parent.top : hdr.bottom
                left: root.wide ? rail.right : parent.left
                right: parent.right
                bottom: root.wide ? parent.bottom : bar.top
            }

            // pages cross-fade and drift in slightly
            PageHost {
                shown: root.tab === 0
                Home {
                    id: homeView
                    anchors.fill: parent; mon: mon; link: link; weather: weather; tools: tools; casa: casa; ha: ha
                    onCameraRequested: {
                        if (ha.configured && mon.cfg.haCamera !== "") camFull.shown = true
                        else root.open("settings")
                    }
                    onOpen: root.open(page)
                    onDeckRequested: root.tab = 2
                    onOverviewRequested: root.tab = 1
                }
            }
            PageHost {
                shown: root.tab === 1
                Row {
                    id: ovSwitch
                    anchors { top: parent.top; topMargin: units.gu(0.8); horizontalCenter: parent.horizontalCenter }
                    spacing: units.gu(0.8)
                    Repeater {
                        model: ["PC", "Home server"]
                        delegate: Rectangle {
                            readonly property bool sel: root.ovServer === (index === 1)
                            width: Math.min(units.gu(20), (content.width - units.gu(3.2)) / 2); height: units.gu(4)
                            radius: height / 2
                            color: Qt.rgba(Skin.accent.r, Skin.accent.g, Skin.accent.b, sel ? 0.34 : 0.08)
                            border.width: 1; border.color: sel ? Skin.accent : Skin.cardBorder
                            PLabel { anchors.centerIn: parent; text: modelData; color: sel ? Skin.text : Skin.sub }
                            MouseArea { anchors.fill: parent; onClicked: root.ovServer = index === 1 }
                        }
                    }
                }
                Item {
                    anchors { left: parent.left; right: parent.right; bottom: parent.bottom; top: ovSwitch.bottom }
                    Dashboard { anchors.fill: parent; visible: !root.ovServer; mon: mon; onScanRequested: root.scanning = true }
                    Server { anchors.fill: parent; visible: root.ovServer; mon: mon; casa: casa; onSettingsRequested: root.open("settings") }
                }
            }
            PageHost { shown: root.tab === 2; Deck { anchors.fill: parent; mon: mon; link: link; onScanRequested: root.scanning = true; onOpen: root.open(page) } }
            PageHost { shown: root.tab === 3 && root.sub === ""; More { anchors.fill: parent; mon: mon; onOpen: root.sub = page } }
            PageHost { shown: root.tab === 3 && root.sub === "today"; Today { anchors.fill: parent; mon: mon; weather: weather; tools: tools } }
            PageHost { shown: root.tab === 3 && root.sub === "notifs"; Notes { anchors.fill: parent; link: link } }
            PageHost { shown: root.tab === 3 && root.sub === "mixer"; Mixer { anchors.fill: parent; mon: mon; link: link; active: root.tab === 3 && root.sub === "mixer" } }
            PageHost { shown: root.tab === 3 && root.sub === "server"; Server { anchors.fill: parent; mon: mon; casa: casa; onSettingsRequested: root.open("settings") } }
            PageHost { shown: root.tab === 3 && root.sub === "programs"; Programs { anchors.fill: parent; mon: mon; link: link; active: root.tab === 3 && root.sub === "programs" } }
            PageHost { shown: root.tab === 3 && root.sub === "alerts"; AlertsPage { anchors.fill: parent; mon: mon } }
            PageHost { shown: root.tab === 3 && root.sub === "settings"; SettingsPage { anchors.fill: parent; mon: mon; casa: casa; ha: ha; onScanRequested: root.scanning = true; onTokenScanRequested: { scanner.wantToken = true; root.scanning = true } } }
        }

        // ---- navigation: bottom bar (portrait) / left rail (landscape) ----
        Rectangle {
            id: rail
            visible: root.wide
            anchors { left: parent.left; top: root.full ? parent.top : hdr.bottom; bottom: parent.bottom }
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
            readonly property real cellW: root.wide ? width : width / root.tabCount
            readonly property real cellH: root.wide ? height / root.tabCount : height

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
                    { label: "Home", icon: "go-home" },
                    { label: "Overview", icon: "computer-symbolic" },
                    { label: "Deck", icon: "view-grid-symbolic" },
                    { label: "More", icon: "navigation-menu" }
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
                        visible: index === 3 && mon.activeCount > 0
                        width: units.gu(1.2); height: width; radius: width / 2; color: Skin.bad
                        anchors { top: parent.top; topMargin: units.gu(1); horizontalCenter: parent.horizontalCenter; horizontalCenterOffset: units.gu(2) }
                        property bool dim: false
                        opacity: dim ? 0.4 : 1
                        Timer { interval: 800; repeat: true; running: parent.visible && mon.appActive; onTriggered: parent.dim = !parent.dim }
                    }
                    MouseArea { anchors.fill: parent; onClicked: { Sfx.tap(); if (root.tab === index) root.sub = ""; root.tab = index } }
                }
            }
        }

        // short messages from the link ("... finished", errors)
        Rectangle {
            z: 15
            visible: link.toast !== ""
            anchors { horizontalCenter: content.horizontalCenter; bottom: content.bottom; bottomMargin: units.gu(1.5) }
            width: Math.min(content.width - units.gu(3), tl.implicitWidth + units.gu(3)); height: tl.height + units.gu(1.6)
            radius: height / 2; color: "#f0141820"; border.width: 1; border.color: Skin.accent
            PLabel { id: tl; anchors.centerIn: parent; width: Math.min(implicitWidth, content.width - units.gu(6)); text: link.toast; color: Skin.text; elide: Text.ElideRight }
        }

        NightClock { anchors.fill: parent; z: 18; mon: mon; link: link; weather: weather }
        CameraFull { id: camFull; anchors.fill: parent; z: 19; ha: ha }
        MotionAlert { id: motionAlert; anchors.fill: parent; z: 19.5; ha: ha; link: link; viewing: camFull.shown; onView: camFull.shown = true }
        Approve { anchors.fill: parent; z: 20; link: link }

        ScanPage {
            id: scanner
            anchors.fill: parent
            z: 30
            mon: mon
            opacity: root.scanning ? 1 : 0
            visible: opacity > 0.01
            Behavior on opacity { NumberAnimation { duration: 220 } }
            onClosed: { root.scanning = false; if (manual || wantToken) root.open("settings"); wantToken = false }
        }
    }
}
