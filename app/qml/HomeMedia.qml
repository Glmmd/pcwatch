import QtQuick 2.12
import Lomiri.Components 1.3
import "."

// Player: track, progress, transport and PC volume.
Item {
    id: p
    property var link
    readonly property var m: link.media
    readonly property var a: link.audio
    property int pos: 0
    readonly property real zm: Math.max(0.85, Math.min(1.6, height / units.gu(16), width / units.gu(34)))
    onMChanged: pos = (m && m.pos) || 0
    function mmss(s) { var r = s % 60; return Math.floor(s / 60) + ":" + (r < 10 ? "0" : "") + r }
    Timer { interval: 1000; repeat: true; running: p.visible && p.m !== null && p.m.playing && p.m.dur > 0; onTriggered: p.pos = Math.min(p.m.dur, p.pos + 1) }

    Row {
        id: head
        visible: p.height >= units.gu(9)
        width: parent.width; spacing: units.gu(1.4)
        Rectangle {
            id: art
            width: Math.min(units.gu(8) * p.zm, p.height * 0.34, p.width * 0.28); height: width; radius: units.gu(1.4)
            color: "transparent"
            gradient: shot.visible ? null : plain
            Gradient {
                id: plain
                GradientStop { position: 0.0; color: "#e879f9" }
                GradientStop { position: 1.0; color: "#4f46e5" }
            }
            Icon { anchors.centerIn: parent; visible: !shot.visible; width: parent.width * 0.5; height: width; name: "stock_music"; color: "white" }
            // the cover, or the playing app's own icon, over the default tile
            Image { id: pic; visible: false; source: p.link.art; fillMode: Image.PreserveAspectCrop; asynchronous: true }
            LomiriShape {
                id: shot
                anchors.fill: parent
                visible: p.link.art !== "" && pic.status === Image.Ready
                radius: "medium"
                backgroundColor: "#11151b"
                source: pic
                sourceFillMode: LomiriShape.PreserveAspectCrop
            }
        }
        Column {
            width: parent.width - art.width - parent.spacing
            anchors.verticalCenter: art.verticalCenter
            PLabel { width: parent.width; elide: Text.ElideRight; color: Skin.text; font.pixelSize: units.gu(2.1) * p.zm; font.weight: Font.DemiBold; text: p.m && p.m.title !== "" ? p.m.title : "Nothing playing" }
            PLabel { width: parent.width; elide: Text.ElideRight; color: Skin.sub; font.pixelSize: units.gu(1.5) * p.zm; text: p.m ? p.m.artist : "" }
        }
    }
    Column {
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        spacing: units.gu(0.6)
        Item {
            id: seek
            width: parent.width; height: units.gu(seek.can ? 3.2 : 2.2)
            visible: p.m !== null && p.m.dur > 0 && p.height >= units.gu(15)
            readonly property bool can: p.m !== null && p.m.seek === true     // else it only shows progress
            property int drag: -1
            readonly property int at: drag >= 0 ? drag : p.pos
            readonly property real part: p.m && p.m.dur > 0 ? Math.min(1, at / p.m.dur) : 0
            function to(x) { return Math.round(Math.max(0, Math.min(1, x / width)) * p.m.dur) }
            Rectangle {
                y: seek.can ? units.gu(0.7) : 0
                width: parent.width; height: units.gu(0.6); radius: height / 2; color: Skin.track
                Rectangle { height: parent.height; radius: parent.radius; color: Skin.text; width: parent.width * seek.part }
            }
            Rectangle {
                visible: seek.can
                x: (seek.width - width) * seek.part; y: units.gu(0.1); width: units.gu(1.8); height: width; radius: width / 2; color: Skin.text
            }
            MouseArea {
                enabled: seek.can
                anchors { fill: parent; topMargin: -units.gu(1) }
                preventStealing: true
                onPressed: seek.drag = seek.to(mouse.x)
                onPositionChanged: seek.drag = seek.to(mouse.x)
                onReleased: { var v = seek.drag; p.pos = v; seek.drag = -1; p.link.act("seek", "", v) }
                onCanceled: seek.drag = -1
            }
            PLabel { anchors.bottom: parent.bottom; text: p.mmss(seek.at); color: seek.drag >= 0 ? Skin.text : Skin.sub; textSize: Label.XxSmall }
            PLabel { anchors { bottom: parent.bottom; right: parent.right } text: p.m ? p.mmss(p.m.dur) : ""; color: Skin.sub; textSize: Label.XxSmall }
        }
        Row {
            id: ctl
            width: parent.width; spacing: units.gu(1)
            readonly property real k: Math.min(p.height / units.gu(11), p.width / units.gu(30), 1.45) < 1 ? Math.min(1, p.height / units.gu(9), p.width / units.gu(19)) : Math.min(p.height / units.gu(11), p.width / units.gu(30), 1.45)
            readonly property bool slider: p.width >= units.gu(30)
            Repeater {
                model: ["prev", "playpause", "next"]
                delegate: Rectangle {
                    readonly property bool main: modelData === "playpause"
                    anchors.verticalCenter: parent.verticalCenter
                    width: units.gu(main ? 5.6 : 4.4) * ctl.k; height: width; radius: width / 2
                    color: main ? Skin.text : ma.pressed ? Skin.track : "transparent"
                    scale: ma.pressed ? 0.92 : 1
                    Icon {
                        anchors.centerIn: parent; width: parent.width * 0.46; height: width
                        color: main ? "#0b0e12" : Skin.text
                        name: modelData === "prev" ? "media-skip-backward" : modelData === "next" ? "media-skip-forward"
                              : p.m && p.m.playing ? "media-playback-pause" : "media-playback-start"
                    }
                    MouseArea { id: ma; anchors.fill: parent; onClicked: { Sfx.tap(); p.link.act("media", modelData) } }
                }
            }
            Icon {
                anchors.verticalCenter: parent.verticalCenter; width: units.gu(2.6); height: width; color: Skin.text
                name: p.a && p.a.muted ? "audio-volume-muted" : "audio-volume-high"
                MouseArea { anchors.fill: parent; anchors.margins: -units.gu(1); onClicked: p.link.act("mute") }
            }
            Item {
                id: vs
                visible: ctl.slider
                anchors.verticalCenter: parent.verticalCenter
                width: Math.max(units.gu(4), parent.width - units.gu(5.6 + 4.4 * 2) * ctl.k - units.gu(2.6) - parent.spacing * 4); height: units.gu(4)
                property int drag: -1
                readonly property int v: drag >= 0 ? drag : p.a && p.a.ok ? p.a.volume : 0
                function at(x) { return Math.round(Math.max(0, Math.min(1, x / width)) * 100) }
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: units.gu(0.6); radius: height / 2; color: Skin.track
                    Rectangle { height: parent.height; radius: parent.radius; color: Skin.text; width: parent.width * vs.v / 100 }
                }
                Rectangle { anchors.verticalCenter: parent.verticalCenter; x: (vs.width - width) * vs.v / 100; width: units.gu(1.8); height: width; radius: width / 2; color: Skin.text }
                MouseArea {
                    anchors.fill: parent; preventStealing: true
                    onPressed: vs.drag = vs.at(mouse.x)
                    onPositionChanged: vs.drag = vs.at(mouse.x)
                    onReleased: { p.link.act("volume", "", vs.drag); vs.drag = -1 }
                    onCanceled: vs.drag = -1
                }
            }
        }
    }
}
