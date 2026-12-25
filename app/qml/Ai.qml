import QtQuick 2.12
import Lomiri.Components 1.3
import "."

// Claude Code: usage limits, running sessions and waiting permission requests.
Flickable {
    id: fl
    property var mon
    property var link
    signal scanRequested()
    readonly property var c: link.claude

    contentHeight: col.height + units.gu(3)
    clip: true
    boundsBehavior: Flickable.StopAtBounds

    function until(t) {
        var s = Math.max(0, t - c.now)
        var d = Math.floor(s / 86400), h = Math.floor(s % 86400 / 3600), m = Math.floor(s % 3600 / 60)
        return d > 0 ? d + "d " + h + "h" : h > 0 ? h + "h " + m + "m" : m + "m"
    }

    Column {
        id: col
        x: units.gu(1.2); y: units.gu(1.2)
        width: fl.width - x * 2
        spacing: units.gu(1.2)

        PairNote { link: fl.link; onScanRequested: fl.scanRequested() }

        Card {
            visible: fl.c !== null && !fl.c.linked
            title: "Not connected to Claude Code"
            PLabel { width: parent.width; wrapMode: Text.Wrap; color: Skin.sub; text: "On the PC, tick \"Claude Code panel\" in the PC Watch tray menu, then restart your Claude Code sessions." }
        }

        Card {
            visible: fl.c !== null && fl.c.linked
            title: "Usage limits"
            Repeater {
                model: fl.c ? [{ name: "5 hours", l: fl.c.fiveHour }, { name: "7 days", l: fl.c.sevenDay }] : []
                delegate: Column {
                    width: parent.width; spacing: units.gu(0.4)
                    Item {
                        width: parent.width; height: n.height
                        PLabel { id: n; text: modelData.name; color: Skin.text }
                        PLabel {
                            anchors.right: parent.right; color: Skin.sub; textSize: Label.Small
                            text: modelData.l ? Math.round(modelData.l.used_percentage) + "%  ·  resets in " + fl.until(modelData.l.resets_at) : "waiting for Claude Code"
                        }
                    }
                    Bar { width: parent.width; fraction: modelData.l ? modelData.l.used_percentage / 100 : 0; barColor: fl.mon.levelColor(fraction * 100, 70, 90) }
                }
            }
        }

        Repeater {
            model: fl.c ? fl.c.sessions : []
            delegate: Card {
                readonly property color tone: modelData.state === "waiting" ? Skin.warn : modelData.state === "working" ? Skin.accent : modelData.state === "done" ? Skin.ok : Skin.sub
                title: modelData.project || "session"
                note: ({ working: "working", waiting: "needs you", done: "finished", idle: "ready" })[modelData.state]
                Row {
                    spacing: units.gu(1)
                    Rectangle { width: units.gu(1.2); height: width; radius: width / 2; color: tone; anchors.verticalCenter: parent.verticalCenter }
                    PLabel {
                        color: Skin.sub; textSize: Label.Small
                        text: (modelData.tool !== "" ? modelData.tool + "  ·  " : "") + (modelData.context >= 0 ? "context " + modelData.context + "%" : "")
                    }
                }
                PLabel { visible: text !== ""; width: parent.width; wrapMode: Text.Wrap; maximumLineCount: 4; elide: Text.ElideRight; color: Skin.text; textSize: Label.Small; textFormat: Text.PlainText; text: modelData.last }
            }
        }

        PLabel {
            visible: fl.c !== null && fl.c.linked
            width: parent.width; wrapMode: Text.Wrap; color: Skin.sub; textSize: Label.Small
            text: (fl.c && fl.c.sessions.length === 0 ? "No sessions yet. They appear when Claude Code does something.\n" : "")
                  + (fl.c && fl.c.approvals ? "Permission requests can be answered here." : "Answering permission requests from the phone is off. Turn it on in the PC's tray menu.")
        }
    }
}
