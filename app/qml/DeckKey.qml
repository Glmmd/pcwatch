import QtQuick 2.12
import Lomiri.Components 1.3
import "."

// One key of the control deck: a softly tinted tile with a line icon and a label.
Rectangle {
    id: k
    property string label: ""
    property string icon: ""
    property color tint: Skin.accent
    property bool active: false
    signal clicked()
    signal held()
    property real iconMax: units.gu(4.6)

    radius: units.gu(2.2)
    border.width: 1
    border.color: Qt.rgba(tint.r, tint.g, tint.b, active ? 0.95 : 0.26)
    scale: ma.pressed ? 0.95 : 1
    opacity: enabled ? 1 : 0.35
    Behavior on scale { NumberAnimation { duration: 90 } }
    gradient: Gradient {
        GradientStop { position: 0.0; color: Qt.rgba(k.tint.r, k.tint.g, k.tint.b, ma.pressed ? 0.45 : k.active ? 0.36 : 0.17) }
        GradientStop { position: 1.0; color: Qt.rgba(k.tint.r, k.tint.g, k.tint.b, ma.pressed ? 0.30 : k.active ? 0.22 : 0.07) }
    }

    Column {
        anchors.centerIn: parent
        width: parent.width - units.gu(1.2)
        spacing: units.gu(0.9)
        Icon {
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.min(k.iconMax, k.height * 0.36, k.width * 0.5); height: width
            name: k.icon; color: Skin.text
        }
        PLabel {
            visible: text !== ""
            width: parent.width; horizontalAlignment: Text.AlignHCenter
            text: k.label; color: Skin.text; font.weight: Font.DemiBold
            elide: Text.ElideRight
        }
    }
    MouseArea { id: ma; anchors.fill: parent; onClicked: { Sfx.tap(); k.clicked() } onPressAndHold: k.held() }
}
