import QtQuick 2.12
import Lomiri.Components 1.3
import "."

// The PC's notifications, newest first.
Item {
    id: pg
    property var link
    readonly property var list: link.notes

    PLabel {
        anchors.centerIn: parent; width: parent.width - units.gu(6); visible: pg.list.length === 0
        horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; color: Skin.sub
        text: !pg.link.ok ? "Not connected" : !pg.link.notesOn ? "Switched off. On the PC, tick \"Show PC notifications on phone\" in the tray icon." : pg.link.notesError !== "" ? pg.link.notesError : "No notifications"
    }
    PButton {
        id: clear
        visible: pg.list.length > 0
        anchors { top: parent.top; right: parent.right; margins: units.gu(1.2) }
        small: true; tone: "neutral"; text: "Clear all"
        onClicked: pg.link.clearNotes()
    }
    ListView {
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; top: clear.visible ? clear.bottom : parent.top; margins: units.gu(1.2) }
        clip: true; spacing: units.gu(1)
        model: pg.list
        boundsBehavior: Flickable.StopAtBounds
        delegate: Rectangle {
            width: parent ? parent.width : 0; height: col.height + units.gu(2)
            radius: units.gu(1.6); color: Skin.cardTop; border.width: 1; border.color: Skin.cardBorder
            Column {
                id: col
                x: units.gu(1.4); y: units.gu(1); width: parent.width - x * 2
                Item {
                    width: parent.width; height: an.height
                    PLabel { id: an; text: modelData.app; color: Skin.accent; textSize: Label.XSmall; font.weight: Font.Bold; textFormat: Text.PlainText }
                    PLabel { anchors { right: parent.right; rightMargin: units.gu(4) } text: Qt.formatDateTime(new Date(modelData.at * 1000), "ddd HH:mm"); color: Skin.sub; textSize: Label.XSmall }
                }
                PLabel { width: parent.width; wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight; text: modelData.title; color: Skin.text; textFormat: Text.PlainText }
                PLabel { width: parent.width; wrapMode: Text.Wrap; maximumLineCount: 4; elide: Text.ElideRight; visible: text !== ""; text: modelData.body; color: Skin.sub; textSize: Label.Small; textFormat: Text.PlainText }
            }
            PLabel {
                anchors { right: parent.right; top: parent.top; rightMargin: units.gu(1.4); topMargin: units.gu(0.6) }
                text: "✕"; color: Skin.sub; textSize: Label.Large
                MouseArea { anchors.fill: parent; anchors.margins: -units.gu(1.2); onClicked: pg.link.dismissNote(modelData) }
            }
        }
    }
}
