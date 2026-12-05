import QtQuick 2.12
import Lomiri.Components 1.3
import "."

// Progress bar. Glides to each new value instead of jumping. Cyber: thin, square, with tick marks.
Rectangle {
    id: bar
    property real fraction: 0
    property color barColor: Skin.ok
    width: parent ? parent.width : 0
    height: Skin.cyber ? units.gu(0.8) : units.gu(1.1)
    radius: Skin.cyber ? 1 : height / 2
    color: Skin.track
    Behavior on barColor { ColorAnimation { duration: 500 } }
    border.width: Skin.glossy || Skin.glass ? 1 : 0
    border.color: Qt.rgba(0, 0, 0, 0.5)

    Rectangle {
        id: fill
        width: Math.max(Skin.cyber ? 2 : parent.height, parent.width * Math.min(1, Math.max(0, fraction)))
        height: parent.height; radius: parent.radius
        Behavior on width { NumberAnimation { duration: 800; easing.type: Easing.OutCubic } }
        color: Skin.plain ? barColor : "transparent"
        gradient: Skin.plain ? null : fancy
        Gradient {
            id: fancy
            GradientStop { position: 0.0; color: Qt.lighter(barColor, 1.5) }
            GradientStop { position: 0.55; color: barColor }
            GradientStop { position: 1.0; color: Qt.darker(barColor, 1.25) }
        }
    }

    // tick marks every 10 %
    Repeater {
        model: Skin.cyber ? 9 : 0
        delegate: Rectangle {
            x: bar.width * (index + 1) / 10; width: 1; height: bar.height
            color: "#000000"; opacity: 0.85
        }
    }
}
