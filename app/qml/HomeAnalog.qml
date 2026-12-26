import QtQuick 2.12
import Lomiri.Components 1.3
import "."

// A clock with hands, as large as the widget allows.
Item {
    id: c
    property var mon
    property date now: new Date()
    Timer { interval: 1000; repeat: true; running: c.mon.appActive; triggeredOnStart: true; onTriggered: c.now = new Date() }

    Item {
        id: face
        anchors.centerIn: parent
        width: Math.min(c.width, c.height); height: width
        readonly property real r: width / 2

        Rectangle { anchors.fill: parent; radius: width / 2; color: "transparent"; border.width: Math.max(1, face.r * 0.02); border.color: Skin.cardBorder }

        // minute marks; every fifth one is an hour
        Repeater {
            model: face.r > units.gu(6) ? 60 : 12
            delegate: Item {
                readonly property bool hour: face.r <= units.gu(6) || index % 5 === 0
                anchors.fill: parent
                rotation: index * (face.r > units.gu(6) ? 6 : 30)
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: face.r * 0.07
                    width: Math.max(1, face.r * (parent.hour ? 0.028 : 0.01)); height: face.r * (parent.hour ? 0.11 : 0.05)
                    radius: width / 2; antialiasing: true
                    color: parent.hour ? Skin.text : Skin.sub
                }
            }
        }
        Repeater {
            model: face.r > units.gu(8) ? 12 : 0
            delegate: PLabel {
                readonly property real a: (index + 1) * Math.PI / 6
                x: face.r + Math.sin(a) * face.r * 0.66 - width / 2
                y: face.r - Math.cos(a) * face.r * 0.66 - height / 2
                text: index + 1; color: Skin.text; font.pixelSize: face.r * 0.14
            }
        }
        PLabel {
            visible: face.r > units.gu(8)
            anchors.horizontalCenter: parent.horizontalCenter
            y: face.r * 1.2
            text: Qt.formatDate(c.now, "ddd d MMM"); color: Skin.sub; font.pixelSize: face.r * 0.11
        }

        // hour, minute and second hands, each turning about the middle with a short tail
        Repeater {
            model: [ { len: 0.50, wid: 0.065, tail: 0.08 }, { len: 0.76, wid: 0.042, tail: 0.10 }, { len: 0.82, wid: 0.016, tail: 0.18 } ]
            delegate: Item {
                anchors.fill: parent
                rotation: index === 0 ? (c.now.getHours() % 12) * 30 + c.now.getMinutes() * 0.5
                        : index === 1 ? c.now.getMinutes() * 6 + c.now.getSeconds() * 0.1
                        : c.now.getSeconds() * 6
                Rectangle {
                    x: face.r - width / 2; y: face.r * (1 - modelData.len)
                    width: Math.max(1, face.r * modelData.wid); height: face.r * (modelData.len + modelData.tail)
                    radius: width / 2; antialiasing: true
                    color: index === 2 ? Skin.accent : Skin.text
                }
            }
        }
        Rectangle { anchors.centerIn: parent; width: face.r * 0.11; height: width; radius: width / 2; color: Skin.accent }
    }
}
