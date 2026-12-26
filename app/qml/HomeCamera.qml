import QtQuick 2.12
import Lomiri.Components 1.3
import "."

Item {
    id: c
    property var ha
    readonly property bool ready: ha.configured && ha.cfg.haCamera !== ""
    PLabel {
        visible: !c.ready
        width: parent.width; wrapMode: Text.Wrap; color: Skin.sub
        text: !c.ha.configured ? "Tap to connect Home Assistant" : "Tap to choose a camera"
    }
    Loader {
        anchors.fill: parent
        active: c.ready
        sourceComponent: CameraView { ha: c.ha }
    }
}
