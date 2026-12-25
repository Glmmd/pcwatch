import QtQuick 2.12
import Lomiri.Components 1.3
import "."

// What Claude Code is doing right now: the request, the current step and the steps before it.
Item {
    id: c
    property var link
    property real k: 1
    readonly property real small: units.gu(1.45) * k
    readonly property real body: units.gu(1.75) * k
    readonly property var list: link.claude ? link.claude.sessions : []
    // whoever needs you first, then whoever is working, then the most recent
    readonly property var s: {
        var want = ["waiting", "working"]
        for (var w = 0; w < want.length; w++) for (var i = 0; i < list.length; i++) if (list[i].state === want[w]) return list[i]
        return list.length ? list[0] : null
    }
    readonly property color tone: !s ? Skin.sub : s.state === "working" ? Skin.accent : s.state === "waiting" ? Skin.bad : s.state === "done" ? Skin.ok : Skin.sub
    clip: true

    PLabel {
        visible: c.s === null; width: parent.width; wrapMode: Text.Wrap; color: Skin.sub; font.pixelSize: c.small
        text: c.link.claude && c.link.claude.linked ? "Claude Code is quiet" : "Turn on \"Claude Code panel\" in the PC's tray"
    }
    Column {
        id: col
        visible: c.s !== null
        width: parent.width
        spacing: units.gu(0.4)
        Item {
            width: parent.width; height: units.gu(2.6) * c.k
            Rectangle { id: dot; anchors.verticalCenter: parent.verticalCenter; width: units.gu(1.2); height: width; radius: width / 2; color: c.tone }
            PLabel { anchors { left: dot.right; leftMargin: units.gu(0.8); right: st.left; verticalCenter: parent.verticalCenter } elide: Text.ElideRight; color: Skin.text; font.weight: Font.DemiBold; font.pixelSize: c.body
                text: c.s ? c.s.project + (c.list.length > 1 ? "  +" + (c.list.length - 1) : "") : "" }
            PLabel { id: st; anchors { right: parent.right; verticalCenter: parent.verticalCenter } color: c.tone; font.pixelSize: c.small
                text: c.s ? ({ working: "working", waiting: "needs you", done: "finished", idle: "ready" })[c.s.state] : "" }
        }
        PLabel {
            width: parent.width; elide: Text.ElideRight; maximumLineCount: c.height > units.gu(18) * c.k ? 2 : 1; wrapMode: Text.Wrap
            visible: text !== "" && c.height > units.gu(8) * c.k; color: Skin.sub; font.pixelSize: c.small; textFormat: Text.PlainText
            text: c.s && c.s.ask ? "“" + c.s.ask + "”" : ""
        }
        // now
        PLabel {
            width: parent.width; elide: Text.ElideRight; wrapMode: Text.Wrap; textFormat: Text.PlainText; color: Skin.text; font.pixelSize: c.body
            maximumLineCount: c.s && c.s.state === "done" ? Math.max(1, Math.floor((c.height - units.gu(9) * c.k) / (units.gu(2.4) * c.k))) : c.height > units.gu(12) * c.k ? 2 : 1
            visible: text !== ""
            text: !c.s ? "" : c.s.state === "done" ? (c.s.last || "") : (c.s.doing || (c.s.state === "working" ? "Thinking…" : c.s.tool || ""))
        }
        // before that
        Repeater {
            model: c.s && c.s.state !== "done" && c.s.steps ? Math.max(0, Math.min(c.s.steps.length, Math.floor((c.height - units.gu(11) * c.k) / (units.gu(2) * c.k)))) : 0
            delegate: PLabel {
                width: col.width; elide: Text.ElideRight; textFormat: Text.PlainText; color: Skin.sub; font.pixelSize: c.small * 0.92
                text: c.s && c.s.steps && index < c.s.steps.length ? "✓ " + c.s.steps[index] : ""
            }
        }
    }
}
