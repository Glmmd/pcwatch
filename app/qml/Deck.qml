import QtQuick 2.12
import Lomiri.Components 1.3
import "."

// Full-screen control deck: pages of equal keys, swipe sideways for more.
Item {
    id: page
    property var mon
    property var link
    signal scanRequested()
    signal open(string page)
    DeckLogic { id: logic; link: page.link; onOpen: page.open(what) }
    readonly property bool land: width > height
    readonly property int cols: land ? 4 : 3
    readonly property int rows: land ? 3 : 4
    readonly property real gap: units.gu(1.2)

    // Rebuilt only when the PC's list changes, so keys are not recreated on every poll.
    property string listKey: ""
    property var keys: []
    function rebuild() {
        var d = link.deck, j = JSON.stringify(d)
        if (j === listKey) return
        listKey = j
        var out = d.map(logic.shortcut)
        ;logic.builtins.forEach(function (k) { out.push({ kind: k }) })
        keys = out
    }
    Connections { target: link; onState_Changed: page.rebuild() }
    Component.onCompleted: rebuild()

    ListView {
        id: pages
        anchors { left: parent.left; right: parent.right; top: parent.top; bottom: dots.top }
        orientation: ListView.Horizontal
        snapMode: ListView.SnapOneItem
        highlightRangeMode: ListView.StrictlyEnforceRange
        highlightMoveDuration: 250
        boundsBehavior: Flickable.StopAtBounds
        clip: true
        visible: page.link.ok && page.keys.length > 0
        model: Math.ceil(page.keys.length / (page.cols * page.rows))
        delegate: Item {
            width: pages.width; height: pages.height
            readonly property int pageNo: index
            Grid {
                id: g
                anchors { fill: parent; margins: page.gap }
                columns: page.cols; spacing: page.gap
                Repeater {
                    model: page.cols * page.rows
                    delegate: Item {
                        width: (g.width - page.gap * (page.cols - 1)) / page.cols
                        height: (g.height - page.gap * (page.rows - 1)) / page.rows
                        readonly property int n: pageNo * page.cols * page.rows + index
                        readonly property var k: n < page.keys.length ? page.keys[n] : null
                        DeckKey {
                            anchors.fill: parent
                            visible: parent.k !== null
                            label: parent.k ? logic.label(parent.k) : ""
                            icon: parent.k ? logic.iconOf(parent.k) : ""
                            tint: parent.k ? logic.tintOf(parent.k) : Skin.accent
                            active: parent.k !== null && logic.isActive(parent.k)
                            enabled: parent.k === null || parent.k.kind !== "micmute" || (logic.a !== null && logic.a.micOk)
                            onClicked: logic.press(parent.k)
                        }
                    }
                }
            }
        }
    }
    Row {
        id: dots
        anchors { bottom: parent.bottom; horizontalCenter: parent.horizontalCenter }
        height: units.gu(2); spacing: units.gu(0.8)
        Repeater {
            model: pages.visible ? pages.count : 0
            delegate: Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: pages.currentIndex === index ? units.gu(2.2) : units.gu(0.9); height: units.gu(0.9); radius: height / 2
                color: pages.currentIndex === index ? Skin.text : Skin.sub
                Behavior on width { NumberAnimation { duration: 150 } }
                MouseArea { anchors.fill: parent; anchors.margins: -units.gu(1); onClicked: pages.currentIndex = index }
            }
        }
    }

    PairNote {
        visible: !page.link.ok
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: page.gap }
        link: page.link; onScanRequested: page.scanRequested()
    }
}
