import QtQuick 2.12
import Lomiri.Components 1.3
import "."

// One volume slider per program on the PC.
Item {
    id: pg
    property var mon
    property var link
    property bool active: false
    readonly property var list: link.mixer

    Timer {
        interval: 1500; repeat: true; triggeredOnStart: true
        running: pg.active && pg.mon.appActive && pg.link.paired
        onTriggered: pg.link.call({ op: "mixer" })
    }

    PLabel {
        anchors.centerIn: parent; visible: pg.list.length === 0; color: Skin.sub
        text: !pg.link.ok ? "Not connected" : "Nothing on the PC is using sound"
    }
    GridView {
        id: grid
        anchors { fill: parent; margins: units.gu(0.6) }
        clip: true
        readonly property int cols: width > units.gu(62) ? 2 : 1
        cellWidth: width / cols; cellHeight: units.gu(10)
        model: pg.list.length
        boundsBehavior: Flickable.StopAtBounds
        delegate: Item {
            readonly property var d: index < pg.list.length ? pg.list[index] : ({ key: "", name: "", volume: 0, muted: false, active: false })
            width: grid.cellWidth; height: grid.cellHeight
            Rectangle {
                anchors { fill: parent; margins: units.gu(0.6) }
                radius: units.gu(1.8); color: Skin.cardTop; border.width: 1; border.color: d.active ? Skin.accent : Skin.cardBorder
                PLabel { x: units.gu(1.6); y: units.gu(0.9); width: parent.width - units.gu(10); elide: Text.ElideRight; text: d.name; color: Skin.text }
                PLabel { anchors { right: parent.right; rightMargin: units.gu(1.6); top: parent.top; topMargin: units.gu(0.9) } text: d.muted ? "muted" : d.volume + "%"; color: Skin.sub }
                Icon {
                    id: mute
                    anchors { left: parent.left; leftMargin: units.gu(1.6); bottom: parent.bottom; bottomMargin: units.gu(1.4) }
                    width: units.gu(3); height: width; color: d.muted ? Skin.warn : Skin.text
                    name: d.muted ? "audio-volume-muted" : "audio-volume-high"
                    MouseArea { anchors.fill: parent; anchors.margins: -units.gu(1.2); onClicked: pg.link.act("appmute", d.key) }
                }
                VolumeBar {
                    anchors { left: mute.right; leftMargin: units.gu(1.6); right: parent.right; rightMargin: units.gu(1.6); verticalCenter: mute.verticalCenter }
                    level: d.volume
                    onChosen: pg.link.act("appvol", d.key, value)
                }
            }
        }
    }
}
