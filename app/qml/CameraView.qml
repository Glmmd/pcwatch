import QtQuick 2.12
import Lomiri.Components 1.3
import "."

// Still pictures from the camera, one after another. Two images take turns so it never blinks.
Item {
    id: v
    property var ha
    property int every: 1500          // ms between pictures
    property bool running: true
    readonly property bool live: running && visible && ha.mon.appActive
    property bool front: false        // which of the two is showing
    property bool loading: false
    property real asked: 0
    property int errors: 0
    property bool got: false

    property bool counted: false      // in ha.viewers exactly once
    function count(on) { if (on !== counted) { counted = on; ha.viewers += on ? 1 : -1 } }
    onLiveChanged: { count(live); loading = false }
    Component.onCompleted: count(live)
    Component.onDestruction: count(false)

    function next() {
        var u = ha.picture()
        if (u === "") return
        loading = true; asked = Date.now()
        var back = front ? b : a      // the hidden one: the other stays on screen meanwhile
        back.source = u + "&_=" + asked
    }
    function done(img) {
        if (img !== (front ? b : a)) return
        if (img.status === Image.Ready) { front = !front; loading = false; errors = 0; got = true }
        else if (img.status === Image.Error) { loading = false; errors++; if (errors === 2) ha.renew() }
    }
    Timer {
        interval: 250; repeat: true; running: v.live
        onTriggered: {
            var waited = Date.now() - v.asked
            if (v.loading) { if (waited > 12000) v.loading = false; return }
            if (waited >= v.every) v.next()
        }
    }

    Image { id: a; anchors.fill: parent; fillMode: Image.PreserveAspectFit; cache: false; asynchronous: true; visible: v.front && v.got; onStatusChanged: v.done(a) }
    Image { id: b; anchors.fill: parent; fillMode: Image.PreserveAspectFit; cache: false; asynchronous: true; visible: !v.front && v.got; onStatusChanged: v.done(b) }
    PLabel {
        visible: !v.got || v.errors > 2 || v.ha.problem !== ""
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; color: "white"; textSize: Label.Small; style: Text.Outline; styleColor: "black"
        text: v.ha.problem !== "" ? v.ha.problem : v.errors > 2 ? "No picture from the camera" : "Loading the camera..."
    }
}
