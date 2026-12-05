import QtQuick 2.12
import Lomiri.Components 1.3

// Wraps one tab page: cross-fades and drifts in slightly when it becomes the active tab.
Item {
    id: host
    property bool shown: false
    default property alias content: inner.data
    anchors.fill: parent
    opacity: shown ? 1 : 0
    visible: opacity > 0.01
    Behavior on opacity { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

    Item {
        id: inner
        width: parent.width; height: parent.height
        x: host.shown ? 0 : units.gu(2)
        Behavior on x { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
    }
}
