import QtQuick 2.12
import Lomiri.Components 1.3
import "."

Item {
    id: pg
    property var mon
    readonly property bool side: width > units.gu(62)     // landscape: status on the left, history on the right
    readonly property real gap: units.gu(1.2)

    Flickable {
        id: left
        x: pg.gap; y: pg.gap
        width: pg.side ? Math.min(pg.width * 0.42, units.gu(48)) : pg.width - pg.gap * 2
        height: pg.side ? pg.height - pg.gap * 2 : top.height
        contentHeight: top.height
        clip: true; interactive: pg.side
        Column {
            id: top
            width: parent.width
            spacing: pg.gap

            Card {
                title: mon.activeCount > 0 ? "Happening now" : "All clear"
                PLabel {
                    visible: mon.activeCount === 0
                    text: "Nothing is wrong with your PC right now."
                    color: Skin.ok; wrapMode: Text.Wrap; width: parent.width
                }
                Repeater {
                    model: { mon.activeAlertsChanged; return Object.keys(mon.activeAlerts) }
                    delegate: Column {
                        width: parent.width
                        readonly property var a: mon.activeAlerts[modelData]
                        PLabel { text: a ? a.title : ""; color: a && a.level === "bad" ? Skin.bad : Skin.warn }
                        PLabel { text: a ? a.text + "  (since " + a.since + ")" : ""; color: Skin.sub; textSize: Label.Small; wrapMode: Text.Wrap; width: parent.width }
                    }
                }
            }

            Row {
                spacing: units.gu(1)
                PButton { text: "Send test alert"; onClicked: mon.notify("Test alert", "This is how alerts look") }
                PButton { text: "Clear history"; tone: "neutral"; onClicked: mon.clearLog() }
            }
        }
    }

    ListView {
        id: hist
        anchors {
            top: pg.side ? parent.top : left.bottom
            left: pg.side ? left.right : parent.left
            right: parent.right; bottom: parent.bottom
            topMargin: pg.gap; leftMargin: pg.gap; rightMargin: pg.gap; bottomMargin: pg.gap
        }
        clip: true; spacing: units.gu(0.9)
        model: mon.log
        boundsBehavior: Flickable.StopAtBounds
        header: PLabel { text: "History"; color: Skin.sub; textSize: Label.Small; height: units.gu(3) }
        add: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 260 } NumberAnimation { property: "x"; from: units.gu(3); duration: 260; easing.type: Easing.OutCubic } }
        displaced: Transition { NumberAnimation { properties: "y"; duration: 220; easing.type: Easing.OutCubic } }
        delegate: Rectangle {
            width: ListView.view.width; height: lc.height + units.gu(1.8); radius: Skin.radius
            border.width: 1; border.color: Skin.cardBorder
            gradient: Gradient {
                GradientStop { position: 0.0; color: Skin.cardTop }
                GradientStop { position: 1.0; color: Skin.cardBot }
            }
            Rectangle { width: units.gu(0.6); height: parent.height - 2; y: 1; x: 1; radius: width / 2; color: level === "bad" ? Skin.bad : level === "ok" ? Skin.ok : Skin.warn }
            Column {
                id: lc
                x: units.gu(1.8); y: units.gu(0.9); width: parent.width - units.gu(2.6)
                PLabel { text: title; color: Skin.text }
                PLabel { text: time + "  " + model.text; color: Skin.sub; textSize: Label.Small; wrapMode: Text.Wrap; width: parent.width }
            }
        }
    }
}
