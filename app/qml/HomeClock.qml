import QtQuick 2.12
import Lomiri.Components 1.3
import "."

// Status line, large clock, date and weather. Lines drop out as the widget gets smaller.
Item {
    id: c
    property var mon
    property var link
    property var weather
    signal weatherTapped()
    property date now: new Date()
    readonly property int waiting: {
        var n = 0, l = link.claude ? link.claude.sessions : []
        for (var i = 0; i < l.length; i++) if (l[i].state === "waiting") n++
        return n + link.prompts.length
    }
    readonly property real zm: Math.max(1, Math.min(1.7, height / units.gu(22), width / units.gu(30)))
    readonly property bool showStatus: height >= units.gu(13)
    readonly property bool showDate: height >= units.gu(9)
    readonly property bool showWeather: height >= units.gu(16) && width >= units.gu(18)
    readonly property real used: ((showStatus ? units.gu(2.4) : 0) + (showDate ? units.gu(3) : 0) + (showWeather ? units.gu(5) : 0)) * zm

    Timer { interval: 1000; repeat: true; running: c.mon.appActive; triggeredOnStart: true; onTriggered: c.now = new Date() }

    Column {
        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter }
        Row {
            visible: c.showStatus
            spacing: units.gu(0.8)
            Rectangle { width: units.gu(1.2); height: width; radius: width / 2; anchors.verticalCenter: parent.verticalCenter; color: c.mon.online ? Skin.ok : Skin.bad }
            PLabel {
                color: Skin.sub; font.pixelSize: units.gu(1.5) * c.zm
                text: !c.mon.online ? "PC offline" : (c.mon.status ? c.mon.status.host : c.mon.cfg.name) + "  ·  " + (c.mon.usb ? "USB" : "Wi-Fi")
            }
            PLabel { visible: c.waiting > 0; text: "·  " + c.waiting + " waiting"; color: Skin.bad; font.pixelSize: units.gu(1.5) * c.zm; font.weight: Font.Bold }
        }
        Row {
            spacing: units.gu(0.8)
            PLabel { id: hm; text: Qt.formatTime(c.now, "HH:mm"); color: Skin.text; font.weight: Font.Light
                font.pixelSize: Math.max(units.gu(3), Math.min((c.height - c.used) * 0.8, c.width * 0.32)) }
            PLabel { visible: c.width > units.gu(26); text: Qt.formatTime(c.now, "ss"); color: Skin.sub; font.pixelSize: hm.font.pixelSize * 0.26; y: hm.font.pixelSize * 0.16 }
        }
        PLabel { visible: c.showDate; width: parent.width; elide: Text.ElideRight; text: Qt.formatDate(c.now, c.width < units.gu(26) ? "ddd d MMM" : "dddd d MMMM"); color: Skin.text; font.pixelSize: c.width < units.gu(26) ? units.gu(1.6) : units.gu(2.2) * c.zm }
        Item {
            visible: c.showWeather
            width: parent.width; height: units.gu(5) * c.zm
            Row {
                anchors.verticalCenter: parent.verticalCenter; spacing: units.gu(1)
                Icon { visible: c.weather.ok; width: units.gu(3.6) * c.zm; height: width; anchors.verticalCenter: parent.verticalCenter; name: c.weather.ok ? c.weather.icon(c.weather.cur.weather_code, c.weather.cur.is_day) : ""; color: c.weather.ok ? c.weather.tint(c.weather.cur.weather_code, c.weather.cur.is_day) : Skin.text }
                PLabel { visible: c.weather.ok; anchors.verticalCenter: parent.verticalCenter; text: c.weather.ok ? Math.round(c.weather.cur.temperature_2m) + "°" : ""; color: Skin.text; font.pixelSize: units.gu(3.2) * c.zm; font.weight: Font.Light }
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    PLabel { text: c.weather.ok ? c.weather.sky(c.weather.cur.weather_code) + "  ·  " + c.weather.city : "Tap to set your city"; color: Skin.text; font.pixelSize: units.gu(1.5) * c.zm }
                    PLabel {
                        visible: c.weather.ok; color: Skin.sub; font.pixelSize: units.gu(1.3) * c.zm
                        text: c.weather.ok ? "↑" + Math.round(c.weather.day.temperature_2m_max[0]) + "° ↓" + Math.round(c.weather.day.temperature_2m_min[0]) + "°  ·  feels " + Math.round(c.weather.cur.apparent_temperature) + "°" : ""
                    }
                }
            }
            MouseArea { anchors.fill: parent; onClicked: c.weatherTapped() }
        }
    }
}
