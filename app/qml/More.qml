import QtQuick 2.12
import Lomiri.Components 1.3
import "."

Flickable {
    id: fl
    property var mon
    signal open(string page)
    contentHeight: col.height + units.gu(3)
    clip: true
    boundsBehavior: Flickable.StopAtBounds

    Column {
        id: col
        x: units.gu(1.2); y: units.gu(1.2)
        width: fl.width - x * 2
        spacing: units.gu(1.2)
        Grid {
            id: g
            width: parent.width; columns: fl.width > fl.height ? 4 : 2; spacing: units.gu(1.2)
            readonly property real cw: (width - spacing * (columns - 1)) / columns
            Btn { width: g.cw; height: units.gu(13); icon: "weather-few-clouds-symbolic"; label: "Today & weather"; onClicked: fl.open("today") }
            Btn { width: g.cw; height: units.gu(13); icon: "message"; label: "PC notifications"; onClicked: fl.open("notifs") }
            Btn { width: g.cw; height: units.gu(13); icon: "audio-volume-high"; label: "App volumes"; onClicked: fl.open("mixer") }
            Btn { width: g.cw; height: units.gu(13); icon: "computer-symbolic"; label: "Home server"; onClicked: fl.open("server") }
            Btn { width: g.cw; height: units.gu(13); icon: "view-list-symbolic"; label: "Busiest programs"; onClicked: fl.open("programs") }
            Btn { width: g.cw; height: units.gu(13); icon: "dialog-warning-symbolic"; label: fl.mon.activeCount > 0 ? "Alerts (" + fl.mon.activeCount + ")" : "Alerts"; tint: fl.mon.activeCount > 0 ? "#ef4444" : Skin.accent; onClicked: fl.open("alerts") }
            Btn { width: g.cw; height: units.gu(13); icon: "settings"; label: "Settings"; onClicked: fl.open("settings") }
        }
    }
}
