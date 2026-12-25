import QtQuick 2.12
import Lomiri.Components 1.3
import "."

// Full-screen question for the oldest waiting Claude Code permission request.
Rectangle {
    id: ap
    property var link
    readonly property var p: link.prompts.length > 0 ? link.prompts[0] : null
    property string shownId: ""
    property string hidden: ""
    property bool armed: false     // buttons work only after a moment, so a stray tap cannot approve

    visible: p !== null && p.id !== hidden && link.ok
    color: "#f206080b"
    onPChanged: {
        var id = p ? p.id : ""
        if (id !== shownId) { shownId = id; armed = false; arm.restart(); body.contentY = 0 }
    }
    Timer { id: arm; interval: 900; onTriggered: ap.armed = true }
    MouseArea { anchors.fill: parent }

    Column {
        id: head
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: units.gu(2) }
        spacing: units.gu(0.6)
        PLabel { text: "CLAUDE CODE ASKS"; color: Skin.warn; font.bold: true; font.letterSpacing: 1.5 }
        PLabel { width: parent.width; elide: Text.ElideRight; color: Skin.text; textSize: Label.Large; textFormat: Text.PlainText; text: ap.p ? ap.p.tool + "  in  " + ap.p.project : "" }
        PLabel { color: Skin.sub; textSize: Label.Small; text: ap.p && ap.link.claude ? Math.max(0, ap.p.expires - ap.link.claude.now) + " s left, then the PC asks" : "" }
    }
    Rectangle {
        anchors { left: parent.left; right: parent.right; top: head.bottom; bottom: buttons.top; margins: units.gu(2) }
        radius: units.gu(1.4); color: "#11151b"; border.width: 1; border.color: Skin.cardBorder
        Flickable {
            id: body
            anchors { fill: parent; margins: units.gu(1.2) }
            clip: true
            contentHeight: t.height
            boundsBehavior: Flickable.StopAtBounds
            Text {
                id: t
                width: body.width
                textFormat: Text.PlainText; wrapMode: Text.WrapAnywhere
                font.family: "Ubuntu Sans Mono"; font.pixelSize: units.gu(1.8); color: "#eef2f6"
                text: ap.p ? ap.p.detail : ""
            }
        }
    }
    Column {
        id: buttons
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: units.gu(2) }
        spacing: units.gu(1)
        Row {
            id: br
            width: parent.width; spacing: units.gu(1)
            Btn { width: (br.width - br.spacing) / 2; label: "Deny"; glyph: "✕"; tint: "#ef4444"; enabled: ap.armed; onClicked: ap.link.act("answer", ap.p.id, 0, false) }
            Btn { width: (br.width - br.spacing) / 2; label: "Allow once"; glyph: "✓"; tint: "#22c55e"; enabled: ap.armed; onClicked: ap.link.act("answer", ap.p.id, 0, true) }
        }
        PButton { anchors.horizontalCenter: parent.horizontalCenter; small: true; tone: "neutral"; text: "Answer on the PC"; onClicked: ap.hidden = ap.p.id }
    }
}
