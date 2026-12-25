import QtQuick 2.12
import Lomiri.Components 1.3
import "."

// A dim clock on black, during the night hours or while the PC is locked. Tap to use the app for a while.
Rectangle {
    id: n
    property var mon
    property var link
    property var weather
    property date now: new Date()
    property real snoozeUntil: 0
    readonly property bool nightTime: {
        var h = now.getHours(), a = mon.cfg.nightFrom, b = mon.cfg.nightTo
        return a === b ? false : a < b ? h >= a && h < b : h >= a || h < b
    }
    readonly property bool pcLocked: link.ok && link.state_ !== null && link.state_.locked === true
    readonly property bool wanted: (mon.cfg.night && nightTime) || (mon.cfg.nightLocked && pcLocked)

    color: "black"
    visible: wanted && now.getTime() > snoozeUntil
    Binding { target: n.mon; property: "nightAwake"; value: n.wanted }

    Timer { interval: 1000; repeat: true; running: n.mon.appActive; triggeredOnStart: true; onTriggered: n.now = new Date() }
    MouseArea { anchors.fill: parent; onClicked: n.snoozeUntil = Date.now() + 120000 }

    Column {
        // drifts a little every minute so the screen does not burn in
        x: (n.width - width) / 2 + ((n.now.getMinutes() % 5) - 2) * units.gu(1)
        y: (n.height - height) / 2 + ((n.now.getMinutes() % 3) - 1) * units.gu(1.5)
        opacity: 0.45
        PLabel { anchors.horizontalCenter: parent.horizontalCenter; text: Qt.formatTime(n.now, "HH:mm"); color: "#cbd5e1"; font.weight: Font.Light; font.pixelSize: Math.min(n.width * 0.27, n.height * 0.45) }
        PLabel { anchors.horizontalCenter: parent.horizontalCenter; color: "#94a3b8"; textSize: Label.Large
            text: Qt.formatDate(n.now, "dddd d MMMM") + (n.weather.ok && n.weather.cur ? "   ·   " + Math.round(n.weather.cur.temperature_2m) + "°" : "") }
        PLabel { anchors.horizontalCenter: parent.horizontalCenter; color: "#64748b"; textSize: Label.Small; text: n.pcLocked ? "PC locked" : " " }
    }
}
