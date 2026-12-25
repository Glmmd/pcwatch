import QtQuick 2.12
import Lomiri.Components 1.3
import "."

Item {
    id: pg
    property var mon
    property var link
    property int armedPid: 0
    Timer { id: disarm; interval: 3000; onTriggered: pg.armedPid = 0 }
    function end(pid, name) {
        if (armedPid !== pid) { armedPid = pid; disarm.restart(); return }
        armedPid = 0
        link.act("kill", name, pid)
    }
    property bool active: false
    onActiveChanged: mon.procsWanted = active

    readonly property int cols: width > units.gu(62) ? 2 : 1
    readonly property real gap: units.gu(1.2)

    Row {
        id: seg
        x: pg.gap; y: pg.gap
        width: Math.min(parent.width - pg.gap * 2, units.gu(50))
        spacing: units.gu(1)
        Repeater {
            model: [{ k: "cpu", t: "By CPU" }, { k: "mem", t: "By memory" }]
            delegate: PButton {
                width: (seg.width - units.gu(1)) / 2
                text: modelData.t
                tone: mon.procSort === modelData.k ? "primary" : "neutral"
                onClicked: mon.procSort = modelData.k
            }
        }
    }

    GridView {
        id: grid
        anchors { top: seg.bottom; topMargin: pg.gap; left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: pg.gap / 2; rightMargin: pg.gap / 2 }
        clip: true
        cellWidth: width / pg.cols
        cellHeight: units.gu(7.4)
        // a count, not the array: cards are kept between refreshes and only their values change
        // (with the array as model every refresh destroyed and rebuilt all cards, and the meters never glided)
        model: mon.procs.length
        boundsBehavior: Flickable.StopAtBounds
        header: PLabel {
            visible: mon.procs.length === 0
            height: visible ? units.gu(5) : 0
            x: pg.gap
            text: mon.online ? "Loading..." : "Not connected"
            color: Skin.sub
        }
        delegate: Item {
            readonly property var modelData: index < mon.procs.length ? mon.procs[index] : ({ pid: 0, name: "", cpu: 0, memMB: 0 })
            width: grid.cellWidth; height: grid.cellHeight
            Rectangle {
                anchors { fill: parent; margins: pg.gap / 2 }
                radius: Skin.radius
                border.width: 1; border.color: Skin.cardBorder
                gradient: Gradient {
                    GradientStop { position: 0.0; color: Skin.cardTop }
                    GradientStop { position: 1.0; color: Skin.cardBot }
                }
                // cpu/mem share as a thin meter along the bottom
                Rectangle {
                    anchors { left: parent.left; bottom: parent.bottom; margins: 1 }
                    height: units.gu(0.5); radius: height / 2
                    width: Math.max(height, (parent.width - 2) * Math.min(1, mon.procSort === "cpu" ? modelData.cpu / 60 : modelData.memMB / 4096))
                    color: mon.procSort === "cpu" ? mon.levelColor(modelData.cpu, 15, 40) : Skin.accent2
                }
                PLabel {
                    x: units.gu(1.4); y: units.gu(1); width: parent.width - units.gu(24)
                    text: modelData.name; elide: Text.ElideRight; color: Skin.text
                }
                PLabel { x: units.gu(1.4); y: units.gu(3.4); text: "PID " + modelData.pid; color: Skin.sub; textSize: Label.XSmall }
                PLabel {
                    anchors { right: parent.right; rightMargin: units.gu(12); top: parent.top; topMargin: units.gu(1) }
                    text: mon.procSort === "cpu" ? modelData.cpu.toFixed(1) + "% CPU" : Math.round(modelData.memMB) + " MB"
                    color: mon.procSort === "cpu" ? mon.levelColor(modelData.cpu, 15, 40) : Skin.accent2
                }
                PLabel {
                    anchors { right: parent.right; rightMargin: units.gu(12); top: parent.top; topMargin: units.gu(3.4) }
                    text: mon.procSort === "cpu" ? Math.round(modelData.memMB) + " MB" : modelData.cpu.toFixed(1) + "% CPU"
                    color: Skin.sub; textSize: Label.XSmall
                }
                PButton {
                    anchors { right: parent.right; rightMargin: units.gu(1); verticalCenter: parent.verticalCenter }
                    width: units.gu(10)
                    small: true; tone: pg.armedPid === modelData.pid ? "danger" : "neutral"
                    text: pg.armedPid === modelData.pid ? "Sure?" : "End"
                    onClicked: pg.end(modelData.pid, modelData.name)
                }
            }
        }
    }
}
