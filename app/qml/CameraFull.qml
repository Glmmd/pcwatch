import QtQuick 2.12
import Lomiri.Components 1.3
import "."

// The camera over the whole screen: live video, with still pictures while it connects and if it can't.
// Tap to close.
Rectangle {
    id: f
    property var ha
    property bool shown: false
    property bool starting: false     // the short wait before the web engine is loaded
    readonly property bool wantLive: shown && ha.cfg.haLive && ha.mon.appActive
    readonly property var video: live.item
    readonly property bool playing: video !== null && video.playing
    readonly property string why: live.status === Loader.Error ? "this phone has no web engine for it" : video !== null ? video.failed : ""
    color: "black"
    visible: shown

    // Written down before the web engine loads: if the app dies meanwhile, the next start switches live
    // video off instead of crashing every time.
    onWantLiveChanged: {
        if (wantLive) { ha.cfg.haLiveTrying = true; wait.restart() }
        else { wait.stop(); starting = false; ha.cfg.haLiveTrying = false }
    }
    onPlayingChanged: playing ? stable.restart() : stable.stop()
    onWhyChanged: if (why !== "") ha.cfg.haLiveTrying = false
    Component.onCompleted: if (ha.cfg.haLiveTrying) { ha.cfg.haLiveTrying = false; ha.cfg.haLive = false }
    Timer { id: wait; interval: 900; onTriggered: f.starting = true }
    // A crash can come a few seconds into the video: trust it only after it has lasted
    Timer { id: stable; interval: 10000; onTriggered: f.ha.cfg.haLiveTrying = false }

    Loader {
        anchors.fill: parent
        active: f.shown
        sourceComponent: CameraView { ha: f.ha; every: 400; running: !f.playing }
    }
    Loader {
        id: live
        anchors.fill: parent
        active: f.wantLive && f.starting
        opacity: f.playing ? 1 : 0
        source: "LiveView.qml"
        onLoaded: item.ha = f.ha          // well before its web page has loaded
    }
    MouseArea { anchors.fill: parent; onClicked: f.shown = false }

    PLabel { anchors { top: parent.top; right: parent.right; margins: units.gu(1.5) } text: "✕"; color: "white"; textSize: Label.XLarge; style: Text.Outline; styleColor: "black" }
    Rectangle {
        visible: f.playing
        anchors { top: parent.top; left: parent.left; margins: units.gu(1.5) }
        width: tag.width + units.gu(1.6); height: tag.height + units.gu(0.6); radius: units.gu(0.6); color: "#dc2626"
        PLabel { id: tag; anchors.centerIn: parent; text: "LIVE"; color: "white"; textSize: Label.Small; font.weight: Font.Bold }
    }
    PButton {
        visible: f.playing
        anchors { bottom: parent.bottom; right: parent.right; margins: units.gu(1.5) }
        tone: "neutral"; small: true
        text: f.video && f.video.sound ? "Sound: on" : "Sound: off"
        onClicked: f.video.sound = !f.video.sound
    }
    PLabel {
        visible: f.shown && !f.playing && f.ha.cfg.haLive
        anchors { top: parent.top; horizontalCenter: parent.horizontalCenter; margins: units.gu(1.5) }
        width: parent.width - units.gu(10); horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap
        color: "white"; textSize: Label.Small; style: Text.Outline; styleColor: "black"
        text: f.why !== "" ? "Still pictures: live video failed (" + f.why + ")" : "Connecting live video..."
    }
}
