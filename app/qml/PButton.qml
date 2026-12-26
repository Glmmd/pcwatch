import QtQuick 2.12
import Lomiri.Components 1.3
import "."

// Skinned button.
//   glossy: chrome-like gradient, hard shine line, sheen sweeping across on tap
//   cyber:  outlined neon, dim tinted fill, UPPERCASE monospaced label
//   glass / flat: translucent / solid
Item {
    id: b
    property string text: ""
    property string tone: "primary"     // primary | neutral | danger
    property bool small: false
    signal clicked()

    implicitWidth: lbl.implicitWidth + units.gu(small ? 3 : 4.5)
    implicitHeight: units.gu(small ? 4.2 : 5.2)
    width: implicitWidth; height: implicitHeight
    opacity: enabled ? 1 : 0.45
    scale: ma.pressed ? 0.965 : 1
    Behavior on scale { NumberAnimation { duration: Skin.fast; easing.type: Easing.OutCubic } }

    readonly property color base: Skin.toneColor(tone)
    readonly property real r: Skin.panel ? height / 2 : Skin.cyber ? units.gu(0.6) : Skin.flat ? units.gu(1) : height / 2.4
    readonly property bool shiny: Skin.glossy || Skin.glass

    Rectangle {      // soft drop shadow
        visible: b.shiny
        anchors.fill: face; anchors.topMargin: units.gu(0.5); anchors.leftMargin: units.gu(0.2); anchors.rightMargin: units.gu(0.2)
        radius: b.r; color: "#000"; opacity: ma.pressed ? 0.15 : 0.35
    }

    Rectangle {
        id: face
        anchors.fill: parent
        radius: b.r
        border.width: Skin.flat || Skin.panel ? 0 : 1
        border.color: Skin.cyber ? b.base : Skin.glass ? Qt.rgba(1, 1, 1, 0.45) : Qt.darker(b.base, 1.9)
        color: Skin.cyber ? Qt.rgba(b.base.r, b.base.g, b.base.b, ma.pressed ? 0.32 : 0.10)
             : Skin.flat ? b.base : Skin.panel ? (ma.pressed ? Qt.lighter(b.base, 1.3) : b.base) : "transparent"
        Behavior on color { ColorAnimation { duration: 120 } }
        gradient: Skin.glossy ? metal : (Skin.glass ? glassFill : null)

        Gradient {
            id: metal
            GradientStop { position: 0.0;  color: Qt.lighter(b.base, ma.pressed ? 1.25 : 1.75) }
            GradientStop { position: 0.48; color: Qt.lighter(b.base, ma.pressed ? 1.0 : 1.2) }
            GradientStop { position: 0.52; color: Qt.darker(b.base, ma.pressed ? 1.4 : 1.15) }
            GradientStop { position: 1.0;  color: Qt.lighter(b.base, ma.pressed ? 1.0 : 1.35) }
        }
        Gradient {
            id: glassFill
            GradientStop { position: 0.0; color: Qt.rgba(b.base.r, b.base.g, b.base.b, ma.pressed ? 0.75 : 0.55) }
            GradientStop { position: 1.0; color: Qt.rgba(b.base.r, b.base.g, b.base.b, ma.pressed ? 0.5 : 0.3) }
        }

        // upper-half gloss
        Rectangle {
            visible: b.shiny
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 1 }
            height: parent.height * 0.48
            radius: b.r
            gradient: Gradient {
                GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, Skin.glossy ? 0.55 : 0.30) }
                GradientStop { position: 1.0; color: Qt.rgba(1, 1, 1, Skin.glossy ? 0.06 : 0.02) }
            }
        }

        // sheen sweeping across on tap
        Item {
            anchors.fill: parent; clip: true
            visible: b.shiny
            Rectangle {
                id: sheen
                width: parent.width * 0.28; height: parent.height * 2
                y: -parent.height / 2
                rotation: 22
                x: -width * 2
                opacity: 0.0
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.0; color: "transparent" }
                    GradientStop { position: 0.5; color: Qt.rgba(1, 1, 1, 0.7) }
                    GradientStop { position: 1.0; color: "transparent" }
                }
            }
        }

        // cyber: small corner notch
        Rectangle { visible: Skin.cyber; x: parent.width - width; y: parent.height - height; width: units.gu(0.9); height: 2; color: b.base }
        Rectangle { visible: Skin.cyber; x: parent.width - width; y: parent.height - height; width: 2; height: units.gu(0.9); color: b.base }
    }

    SequentialAnimation {
        id: sweep
        PropertyAction { target: sheen; property: "x"; value: -sheen.width * 2 }
        PropertyAction { target: sheen; property: "opacity"; value: 1 }
        NumberAnimation { target: sheen; property: "x"; to: b.width + sheen.width; duration: 520; easing.type: Easing.InOutQuad }
        PropertyAction { target: sheen; property: "opacity"; value: 0 }
    }

    PLabel {
        id: lbl
        anchors.centerIn: parent
        text: b.text
        color: Skin.cyber ? b.base : "white"
        textSize: b.small ? Label.Small : Label.Medium
        font.weight: Font.DemiBold
        font.capitalization: Skin.cyber ? Font.AllUppercase : Font.MixedCase
        font.letterSpacing: Skin.cyber ? 1 : 0
        style: Skin.glossy ? Text.Raised : Text.Normal
        styleColor: Qt.rgba(0, 0, 0, 0.55)
    }

    MouseArea {
        id: ma
        anchors.fill: parent
        onClicked: { Sfx.tap(); if (b.shiny) sweep.restart(); b.clicked() }
    }
}
