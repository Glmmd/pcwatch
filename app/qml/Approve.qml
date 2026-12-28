import QtQuick 2.12
import Lomiri.Components 1.3
import "."

// What Claude Code needs from you: Allow/Deny for the oldest waiting permission request, or a
// notice that a question or plan approval is waiting on the PC.
Rectangle {
    id: ap
    property var link
    readonly property var p: link.prompts.length > 0 && link.prompts[0].id !== hidden ? link.prompts[0] : null
    readonly property var w: {
        var l = link.pcWaits
        for (var i = 0; i < l.length; i++) if (!link.pcHidden[l[i].id]) return l[i]
        return null
    }
    property string shownId: ""
    property string hidden: ""
    property bool armed: false     // buttons work only after a moment, so a stray tap cannot approve

    visible: (p !== null || w !== null) && link.ok
    color: Qt.rgba(Skin.bg0.r, Skin.bg0.g, Skin.bg0.b, 0.96)
    onPChanged: {
        var id = p ? p.id : ""
        if (id !== shownId) { shownId = id; armed = false; arm.restart(); body.contentY = 0 }
    }
    Timer { id: arm; interval: 900; onTriggered: ap.armed = true }
    MouseArea { anchors.fill: parent }

    // the app's panel look, as in Card.qml
    Rectangle {
        id: panel
        readonly property real pad: units.gu(1.8 * Skin.dense)
        anchors.centerIn: parent
        width: Math.min(parent.width - units.gu(3), units.gu(70))
        height: ap.p ? parent.height - units.gu(3) : note.height + pad * 2
        radius: Skin.radius
        border.width: 1; border.color: Skin.cardBorder
        gradient: Gradient {
            GradientStop { position: 0.0; color: Skin.cardTop }
            GradientStop { position: 1.0; color: Skin.cardBot }
        }

        // ---- a permission request ----
        Column {
            id: head
            visible: ap.p !== null
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: panel.pad }
            spacing: units.gu(0.6)
            Item {
                width: parent.width; height: cap.height
                PLabel {
                    id: cap
                    text: (Skin.cyber ? "// " : "") + "Claude Code asks"; color: Skin.warn
                    textSize: Label.Small; font.weight: Font.Bold; font.capitalization: Font.AllUppercase; font.letterSpacing: 1.2
                }
                PLabel { anchors.right: parent.right; color: Skin.sub; textSize: Label.Small
                    text: ap.p && ap.link.claude ? Math.max(0, ap.p.expires - ap.link.claude.now) + " s, then the PC asks" : "" }
            }
            PLabel { width: parent.width; elide: Text.ElideRight; color: Skin.text; textSize: Label.Large; textFormat: Text.PlainText; text: ap.p ? ap.p.tool + "  in  " + ap.p.project : "" }
        }
        Rectangle {
            visible: ap.p !== null
            anchors { left: parent.left; right: parent.right; top: head.bottom; bottom: buttons.top; margins: panel.pad }
            radius: Skin.radius / 2; color: Skin.track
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
                    font.family: "Ubuntu Sans Mono"; font.pixelSize: units.gu(1.8); color: Skin.text
                    text: ap.p ? ap.p.detail : ""
                }
            }
        }
        Column {
            id: buttons
            visible: ap.p !== null
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: panel.pad }
            spacing: units.gu(1)
            Row {
                id: br
                width: parent.width; spacing: units.gu(1)
                PButton { width: (br.width - br.spacing) / 2; tone: "danger"; text: "Deny"; enabled: ap.armed; onClicked: ap.link.act("answer", ap.p.id, 0, false) }
                PButton { width: (br.width - br.spacing) / 2; text: "Allow once"; enabled: ap.armed; onClicked: ap.link.act("answer", ap.p.id, 0, true) }
            }
            PButton { anchors.horizontalCenter: parent.horizontalCenter; small: true; tone: "neutral"; text: "Answer on the PC"; onClicked: ap.hidden = ap.p.id }
        }

        // ---- a question or plan: only the PC can answer ----
        Column {
            id: note
            visible: ap.p === null
            x: panel.pad; y: panel.pad
            width: panel.width - panel.pad * 2
            spacing: units.gu(1.2)
            PLabel {
                text: (Skin.cyber ? "// " : "") + "Claude Code"; color: Skin.warn
                textSize: Label.Small; font.weight: Font.Bold; font.capitalization: Font.AllUppercase; font.letterSpacing: 1.2
            }
            PLabel { width: parent.width; wrapMode: Text.Wrap; color: Skin.text; textSize: Label.Large; text: "Claude is waiting on the PC" }
            PLabel {
                width: parent.width; wrapMode: Text.Wrap; color: Skin.sub; textFormat: Text.PlainText
                text: !ap.w ? "" : (ap.w.tool === "ExitPlanMode" ? "A plan needs your approval" : "It has a question for you") + " in " + ap.w.project + "."
            }
            PButton { anchors.horizontalCenter: parent.horizontalCenter; tone: "neutral"; text: "OK"; onClicked: ap.link.hideWait(ap.w.id) }
        }
    }
}
