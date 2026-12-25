import QtQuick 2.12
import Lomiri.Components 1.3
import "."

// Today: weather in detail, pomodoro, timer and notes.
Flickable {
    id: fl
    property var mon
    property var weather
    property var tools
    readonly property var c: weather.cur
    readonly property var d: weather.day

    contentHeight: col.height + units.gu(3)
    clip: true
    boundsBehavior: Flickable.StopAtBounds

    Column {
        id: col
        x: units.gu(1.2); y: units.gu(1.2)
        width: fl.width - x * 2
        spacing: units.gu(1.2)

        Card {
            title: "Today"
            note: fl.weather.city
            Row {
                visible: fl.weather.ok
                spacing: units.gu(2)
                Icon { width: units.gu(8); height: width; anchors.verticalCenter: parent.verticalCenter; name: fl.c ? fl.weather.icon(fl.c.weather_code, fl.c.is_day) : ""; color: fl.c ? fl.weather.tint(fl.c.weather_code, fl.c.is_day) : Skin.text }
                PLabel { anchors.verticalCenter: parent.verticalCenter; text: fl.c ? Math.round(fl.c.temperature_2m) + "°" : ""; color: Skin.text; font.pixelSize: units.gu(7); font.weight: Font.Light }
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    PLabel { text: fl.c ? fl.weather.sky(fl.c.weather_code) : ""; color: Skin.text; textSize: Label.Large }
                    PLabel { color: Skin.sub; text: fl.d && fl.c ? "↑ " + Math.round(fl.d.temperature_2m_max[0]) + "°   ↓ " + Math.round(fl.d.temperature_2m_min[0]) + "°   feels " + Math.round(fl.c.apparent_temperature) + "°" : "" }
                }
            }
            Grid {
                id: facts
                visible: fl.weather.ok
                width: parent.width; columns: width > units.gu(60) ? 6 : 3; spacing: units.gu(0.8)
                Repeater {
                    model: fl.d && fl.c ? [
                        { k: "Rain chance", v: fl.d.precipitation_probability_max[0] + "%" },
                        { k: "Humidity", v: fl.c.relative_humidity_2m + "%" },
                        { k: "Wind", v: Math.round(fl.c.wind_speed_10m) + " km/h" },
                        { k: "UV max", v: Math.round(fl.d.uv_index_max[0]) + "" },
                        { k: "Sunrise", v: fl.d.sunrise[0].substring(11, 16) },
                        { k: "Sunset", v: fl.d.sunset[0].substring(11, 16) }
                    ] : []
                    delegate: Rectangle {
                        width: (facts.width - facts.spacing * (facts.columns - 1)) / facts.columns; height: units.gu(6.5)
                        radius: units.gu(1.2); color: Qt.rgba(1, 1, 1, 0.05)
                        Column {
                            anchors.centerIn: parent
                            PLabel { anchors.horizontalCenter: parent.horizontalCenter; text: modelData.k; color: Skin.sub; textSize: Label.XSmall }
                            PLabel { anchors.horizontalCenter: parent.horizontalCenter; text: modelData.v; color: Skin.text; textSize: Label.Large }
                        }
                    }
                }
            }
            // the coming hours
            ListView {
                visible: fl.weather.ok
                width: parent.width; height: units.gu(11)
                orientation: ListView.Horizontal; clip: true; spacing: units.gu(0.6)
                model: fl.weather.ok ? fl.weather.hours(24) : []
                delegate: Column {
                    width: units.gu(6.5); spacing: units.gu(0.3)
                    PLabel { anchors.horizontalCenter: parent.horizontalCenter; text: index === 0 ? "Now" : modelData.time; color: Skin.sub; textSize: Label.XSmall }
                    Icon { anchors.horizontalCenter: parent.horizontalCenter; width: units.gu(3.5); height: width; name: fl.weather.icon(modelData.code, modelData.isDay); color: fl.weather.tint(modelData.code, modelData.isDay) }
                    PLabel { anchors.horizontalCenter: parent.horizontalCenter; text: Math.round(modelData.t) + "°"; color: Skin.text }
                    PLabel { anchors.horizontalCenter: parent.horizontalCenter; text: modelData.rain > 0 ? modelData.rain + "%" : " "; color: "#60a5fa"; textSize: Label.XSmall }
                }
            }
            // the next days
            Row {
                visible: fl.weather.ok
                width: parent.width
                Repeater {
                    model: fl.d ? fl.d.time.length - 1 : 0
                    delegate: Column {
                        width: parent.width / 3
                        readonly property int n: index + 1
                        PLabel { anchors.horizontalCenter: parent.horizontalCenter; color: Skin.sub; textSize: Label.Small; text: Qt.formatDate(new Date(fl.d.time[n] + "T12:00:00"), "ddd") }
                        Icon { anchors.horizontalCenter: parent.horizontalCenter; width: units.gu(3.5); height: width; name: fl.weather.icon(fl.d.weather_code[n], 1); color: fl.weather.tint(fl.d.weather_code[n], 1) }
                        PLabel { anchors.horizontalCenter: parent.horizontalCenter; color: Skin.text; textSize: Label.Small; text: Math.round(fl.d.temperature_2m_max[n]) + "° / " + Math.round(fl.d.temperature_2m_min[n]) + "°" }
                    }
                }
            }
            Row {
                width: parent.width; spacing: units.gu(1)
                TextField { id: city; width: parent.width - find.width - parent.spacing; placeholderText: "City"; onAccepted: fl.weather.findCity(text) }
                PButton { id: find; small: true; text: "Set"; onClicked: fl.weather.findCity(city.text) }
            }
            PLabel { visible: text !== ""; text: fl.weather.msg; color: Skin.warn; textSize: Label.Small }
            PLabel { text: "Weather data by Open-Meteo.com"; color: Skin.sub; textSize: Label.XSmall }
        }

        Card {
            title: "Pomodoro"
            note: fl.tools.work ? "focus" : "break"
            PLabel { anchors.horizontalCenter: parent.horizontalCenter; text: fl.tools.mmss(fl.tools.pSecs); color: Skin.text; font.pixelSize: units.gu(5) }
            Row {
                anchors.horizontalCenter: parent.horizontalCenter; spacing: units.gu(1)
                PButton { small: true; text: fl.tools.running ? "Pause" : "Start"; onClicked: fl.tools.togglePomo() }
                PButton { small: true; tone: "neutral"; text: "Reset"; onClicked: fl.tools.resetPomo() }
            }
        }

        Card {
            title: "Timer"
            PLabel { anchors.horizontalCenter: parent.horizontalCenter; text: fl.tools.mmss(fl.tools.tSecs); color: Skin.text; font.pixelSize: units.gu(4) }
            Row {
                anchors.horizontalCenter: parent.horizontalCenter; spacing: units.gu(0.8)
                Repeater {
                    model: [1, 5, 10]
                    delegate: PButton { small: true; text: "+" + modelData + " min"; onClicked: fl.tools.addTimer(modelData) }
                }
                PButton { small: true; tone: "neutral"; text: "Stop"; onClicked: fl.tools.stopTimer() }
            }
        }

        Card {
            title: "Notes"
            TextArea {
                width: parent.width; height: units.gu(16); autoSize: false
                placeholderText: "Saved on this phone"
                Component.onCompleted: text = fl.mon.cfg.notes
                onTextChanged: if (text !== fl.mon.cfg.notes) fl.mon.cfg.notes = text
            }
        }
    }
}
