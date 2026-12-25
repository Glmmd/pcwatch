import QtQuick 2.12
import Lomiri.Components 1.3
import "."

// Deck key: a tinted tile with an optional big glyph and a label.
Rectangle {
    id: k
    property string label: ""
    property string glyph: ""
    property string icon: ""
    property color tint: Skin.accent
    property bool active: false
    signal clicked()

    height: units.gu(9)
    radius: units.gu(1.8)
    color: Qt.rgba(tint.r, tint.g, tint.b, ma.pressed ? 0.42 : active ? 0.34 : 0.14)
    border.width: 1
    border.color: Qt.rgba(tint.r, tint.g, tint.b, active ? 0.95 : 0.35)
    scale: ma.pressed ? 0.95 : 1
    opacity: enabled ? 1 : 0.4
    Behavior on scale { NumberAnimation { duration: 90 } }

    Column {
        anchors.centerIn: parent
        width: parent.width - units.gu(1)
        spacing: units.gu(0.5)
        Icon {
            visible: k.icon !== ""
            anchors.horizontalCenter: parent.horizontalCenter
            width: units.gu(3.2); height: width; name: k.icon; color: Skin.text
        }
        PLabel {
            visible: k.glyph !== ""
            anchors.horizontalCenter: parent.horizontalCenter
            text: k.glyph; color: Skin.text; textSize: Label.Large
        }
        PLabel {
            visible: k.label !== ""
            width: parent.width; horizontalAlignment: Text.AlignHCenter
            text: k.label; color: Skin.text; textSize: Label.Small
            elide: Text.ElideRight; maximumLineCount: 2; wrapMode: Text.Wrap
        }
    }
    MouseArea { id: ma; anchors.fill: parent; onClicked: k.clicked() }
}
