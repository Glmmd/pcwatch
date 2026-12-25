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
    height: units.gu(4)

    function at(x) { return Math.round(Math.max(0, Math.min(1, x / width)) * 100) }
    Rectangle {
        anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: units.gu(0.6); radius: height / 2; color: Skin.track
        Rectangle { height: parent.height; radius: parent.radius; color: Skin.text; width: parent.width * vs.shown / 100 }
    }
    Rectangle { anchors.verticalCenter: parent.verticalCenter; x: (vs.width - width) * vs.shown / 100; width: units.gu(1.8); height: width; radius: width / 2; color: Skin.text }
    MouseArea {
        anchors.fill: parent; preventStealing: true
        onPressed: vs.drag = vs.at(mouse.x)
        onPositionChanged: vs.drag = vs.at(mouse.x)
        onReleased: { vs.chosen(vs.drag); vs.drag = -1 }
        onCanceled: vs.drag = -1
    }
}
