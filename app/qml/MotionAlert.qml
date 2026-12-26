import QtQuick 2.12
import Lomiri.Components 1.3
import "."

// Motion at the camera: red edges, a sound and a buzz. The rest of the screen stays usable.
Item {
    id: m
    property var ha
    property var link
    property bool viewing: false      // the full-screen camera is already open
    property bool active: false
    readonly property real edge: units.gu(5)
    readonly property color red: "#ef4444"
    signal view()

    visible: active
    function start() {
        active = true
        stop.restart()
        if (ha.cfg.motionSound) Sfx.play("alert", true)
        if (ha.cfg.motionVibrate && ha.mon.buzz) { try { ha.mon.buzz.start() } catch (e) {} again.restart() }
        if (!ha.mon.appActive) link.comeForward()
    }
    Binding { target: m.ha.mon; property: "alertAwake"; value: m.active || m.viewing }
    Connections { target: m.ha; onMotion: m.start() }
    Timer { id: stop; interval: 10000; onTriggered: m.active = false }
    Timer { id: again; interval: 600; onTriggered: { try { m.ha.mon.buzz.start() } catch (e) {} } }

    Item {
        anchors.fill: parent
        SequentialAnimation on opacity {
            running: m.active && m.ha.mon.appActive; loops: Animation.Infinite
            NumberAnimation { from: 1; to: 0.3; duration: 450 }
            NumberAnimation { from: 0.3; to: 1; duration: 450 }
        }
        Rectangle { width: parent.width; height: m.edge; gradient: Gradient { GradientStop { position: 0; color: m.red } GradientStop { position: 1; color: "transparent" } } }
        Rectangle { width: parent.width; height: m.edge; anchors.bottom: parent.bottom; gradient: Gradient { GradientStop { position: 0; color: "transparent" } GradientStop { position: 1; color: m.red } } }
        Rectangle { width: m.edge; height: parent.height; gradient: Gradient { orientation: Gradient.Horizontal; GradientStop { position: 0; color: m.red } GradientStop { position: 1; color: "transparent" } } }
        Rectangle { width: m.edge; height: parent.height; anchors.right: parent.right; gradient: Gradient { orientation: Gradient.Horizontal; GradientStop { position: 0; color: "transparent" } GradientStop { position: 1; color: m.red } } }
    }

    Row {
        anchors { top: parent.top; topMargin: units.gu(1.5); horizontalCenter: parent.horizontalCenter }
        spacing: units.gu(1)
        PButton { visible: !m.viewing && m.ha.cfg.haCamera !== ""; tone: "danger"; text: "Motion - show camera"; onClicked: { m.active = false; m.view() } }
        PButton { tone: "neutral"; text: "✕"; onClicked: m.active = false }
    }
}
