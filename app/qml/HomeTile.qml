import QtQuick 2.12
import Lomiri.Components 1.3
import "."

// Frame of one Home widget: a soft tile with a coloured caption. Contents fill the space under it.
Rectangle {
    id: t
    property string caption: ""
    property string note: ""
    property color tint: Skin.accent
    default property alias content: body.data
    signal tapped()
    signal held()
    // how big the contents should be drawn: 1 = a normal 2 x 2 widget
    readonly property real k: Math.max(0.8, Math.min(1.8, width / units.gu(22), height / units.gu(13)))

    radius: units.gu(2.2)
    color: Skin.cardTop
    border.width: 1; border.color: Skin.cardBorder
    clip: true

    MouseArea { anchors.fill: parent; onClicked: t.tapped(); onPressAndHold: t.held() }
    PLabel {
        id: cap
        visible: t.caption !== "" && t.height >= units.gu(6.5)
        x: units.gu(1.6); y: units.gu(0.8)
        width: parent.width - x * 2 - (t.note !== "" ? nt.width + units.gu(0.8) : 0); elide: Text.ElideRight
        fontSizeMode: Text.HorizontalFit; minimumPixelSize: units.gu(1)
        text: t.caption; color: t.tint; textSize: Label.Small; font.weight: Font.Bold
        font.capitalization: Font.AllUppercase; font.letterSpacing: 1.2
    }
    PLabel { id: nt; anchors { right: parent.right; rightMargin: units.gu(1.6); verticalCenter: cap.verticalCenter } text: t.note; color: Skin.sub; textSize: Label.Small }
    Item {
        id: body
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; top: cap.visible ? cap.bottom : parent.top; margins: units.gu(1.2); topMargin: units.gu(0.3) }
    }
}
