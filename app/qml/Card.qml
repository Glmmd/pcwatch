import QtQuick 2.12
import Lomiri.Components 1.3
import "."

// Panel with a title; children go into the column below the title.
Rectangle {
    id: card
    property string title: ""
    property string note: ""
    default property alias content: body.data

    radius: Skin.radius
    width: parent ? parent.width : 0
    height: col.height + units.gu(3 * Skin.dense)
    border.width: 1
    border.color: Skin.cardBorder
    gradient: Gradient {
        GradientStop { position: 0.0; color: Skin.cardTop }
        GradientStop { position: 1.0; color: Skin.cardBot }
    }
    Behavior on height { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }

    // glossy highlight on the top part of the panel
    Rectangle {
        visible: Skin.shineAlpha > 0
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 1 }
        height: Math.min(parent.height * 0.4, units.gu(7))
        radius: card.radius
        gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, Skin.shineAlpha) }
            GradientStop { position: 1.0; color: "transparent" }
        }
    }

    // cyber: neon corner brackets
    Rectangle { visible: Skin.cyber; x: -1; y: -1; width: units.gu(1.6); height: 2; color: Skin.accent }
    Rectangle { visible: Skin.cyber; x: -1; y: -1; width: 2; height: units.gu(1.6); color: Skin.accent }
    Rectangle { visible: Skin.cyber; x: parent.width - width + 1; y: parent.height - height + 1; width: units.gu(1.6); height: 2; color: Skin.accent2 }
    Rectangle { visible: Skin.cyber; x: parent.width - width + 1; y: parent.height - height + 1; width: 2; height: units.gu(1.6); color: Skin.accent2 }

    Column {
        id: col
        x: units.gu(1.6 * Skin.dense + 0.2); y: units.gu(1.5 * Skin.dense)
        width: card.width - x * 2
        spacing: units.gu(0.9 * Skin.dense)
        Item {
            width: parent.width; height: card.title !== "" ? t.height : 0
            visible: card.title !== ""
            PLabel {
                id: t
                text: (Skin.cyber ? "// " : "") + card.title
                color: Skin.cyber || Skin.panel ? Skin.accent : Skin.sub
                font.weight: Skin.panel ? Font.Bold : Font.Normal
                textSize: Label.Small; font.capitalization: Font.AllUppercase; font.letterSpacing: Skin.cyber || Skin.panel ? 1.2 : 0.6
            }
            PLabel { anchors.right: parent.right; text: card.note; color: Skin.text; textSize: Label.Small }
        }
        Column { id: body; width: parent.width; spacing: units.gu(0.9 * Skin.dense) }
    }
}
