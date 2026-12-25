import QtQuick 2.12
import Lomiri.Components 1.3
import "."

// A volume slider that follows the PC except while a finger is on it.
Item {
    id: vs
    property int level: 0
    property int drag: -1
    readonly property int shown: drag >= 0 ? drag : level
    signal chosen(int value)
    property bool vertical: false    // bottom = 0, top = 100
    height: units.gu(4)

    function at(x, y) { return Math.round(Math.max(0, Math.min(1, vertical ? 1 - y / height : x / width)) * 100) }
    Rectangle {
        anchors.centerIn: parent
        width: vs.vertical ? units.gu(0.6) : vs.width; height: vs.vertical ? vs.height : units.gu(0.6); radius: units.gu(0.3); color: Skin.track
        Rectangle {
            anchors.bottom: parent.bottom; radius: parent.radius; color: Skin.text
            width: vs.vertical ? parent.width : parent.width * vs.shown / 100
            height: vs.vertical ? parent.height * vs.shown / 100 : parent.height
        }
    }
    Rectangle {
        x: vs.vertical ? (vs.width - width) / 2 : (vs.width - width) * vs.shown / 100
        y: vs.vertical ? (vs.height - height) * (1 - vs.shown / 100) : (vs.height - height) / 2
        width: units.gu(1.8); height: width; radius: width / 2; color: Skin.text
    }
    MouseArea {
        anchors.fill: parent; preventStealing: true
        onPressed: vs.drag = vs.at(mouse.x, mouse.y)
        onPositionChanged: vs.drag = vs.at(mouse.x, mouse.y)
        onReleased: { vs.chosen(vs.drag); vs.drag = -1 }
        onCanceled: vs.drag = -1
    }
}
