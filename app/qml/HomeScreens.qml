import QtQuick 2.12
import Lomiri.Components 1.3
import "."

// One brightness slider for every monitor of the PC.
Item {
    id: s
    property var link
    property bool vertical: false    // upright sliders side by side instead of one under another
    readonly property var l: link.screens
    readonly property int n: l ? l.length : 0
    readonly property real rowH: n > 0 ? Math.min(units.gu(9), height / n) : height
    readonly property bool tall: rowH >= units.gu(6)   // room for the name above the slider

    // read the monitors only while the widget can be seen
    Timer {
        interval: 5000; repeat: true; triggeredOnStart: true
        running: s.visible && s.link.paired && s.link.mon.appActive
        onTriggered: s.link.readScreens()
    }

    PLabel {
        visible: s.n === 0
        width: parent.width; wrapMode: Text.Wrap; color: Skin.sub
        text: !s.link.ok ? (s.link.problem || "Connecting...") : s.l ? "No screen here can be dimmed" : s.link.screensOld ? "Update the agent on the PC" : "Reading the screens..."
    }

    Row {
        visible: s.vertical
        anchors.fill: parent
        Repeater {
            model: s.vertical ? s.n : 0
            delegate: Item {
                id: col
                readonly property var d: index < s.n ? s.l[index] : null
                width: s.width / s.n; height: s.height

                PLabel {
                    id: head
                    width: parent.width; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
                    color: Skin.text; textSize: Label.Small
                    text: col.width >= units.gu(8) ? "Screen " + (index + 1) : index + 1
                }
                PLabel {
                    id: who
                    visible: col.width >= units.gu(13) && col.height >= units.gu(14)
                    anchors.top: head.bottom
                    width: parent.width; height: visible ? implicitHeight : 0
                    horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight; color: Skin.sub; textSize: Label.XSmall
                    text: col.d ? col.d.name : ""
                }
                VolumeBar {
                    id: up
                    vertical: true
                    anchors { top: who.bottom; bottom: val.top; horizontalCenter: parent.horizontalCenter; topMargin: units.gu(0.5); bottomMargin: units.gu(0.3) }
                    width: Math.min(units.gu(6), parent.width)
                    level: col.d ? col.d.level : 0
                    onChosen: s.link.act("bright", col.d.id, value)
                }
                PLabel {
                    id: val
                    anchors.bottom: parent.bottom
                    width: parent.width; horizontalAlignment: Text.AlignHCenter; color: Skin.sub; textSize: Label.Small
                    text: up.shown + "%"
                }
            }
        }
    }

    Column {
        visible: !s.vertical
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width
        Repeater {
            model: s.vertical ? 0 : s.n
            delegate: Item {
                id: row
                readonly property var d: index < s.n ? s.l[index] : null
                width: parent.width; height: s.rowH

                PLabel {
                    id: name
                    y: s.tall ? row.height / 2 - height - units.gu(0.1) : (row.height - height) / 2
                    width: s.tall ? row.width - pct.width - units.gu(1) : Math.min(implicitWidth, row.width * 0.3)
                    elide: Text.ElideRight; color: Skin.text; textSize: Label.Small
                    text: "Screen " + (index + 1) + (s.tall && row.d && row.d.name !== "" ? "  ·  " + row.d.name : "")
                }
                PLabel {
                    id: pct
                    anchors.right: parent.right
                    y: s.tall ? name.y : (row.height - height) / 2
                    width: units.gu(4.5); horizontalAlignment: Text.AlignRight; color: Skin.sub; textSize: Label.Small
                    text: bar.shown + "%"
                }
                VolumeBar {
                    id: bar
                    x: s.tall ? 0 : name.width + units.gu(1.2)
                    y: s.tall ? row.height / 2 : (row.height - height) / 2
                    width: s.tall ? row.width : row.width - x - pct.width - units.gu(0.8)
                    height: Math.min(units.gu(4), s.tall ? row.height / 2 : row.height)
                    level: row.d ? row.d.level : 0
                    onChosen: s.link.act("bright", row.d.id, value)
                }
            }
        }
    }
}
