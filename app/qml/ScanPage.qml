import QtQuick 2.12
import QtMultimedia 5.12
import Lomiri.Components 1.3
import "."

// Full-screen QR scanner. Camera frames are grabbed from the viewfinder a few times a second
// and decoded with jsQR (pure JavaScript, no native plugin needed) in a worker thread.
Item {
    id: sp
    property var mon
    property bool wantToken: false    // scanning a Home Assistant token instead of the PC's code
    property string msg: ""
    property bool busy: false
    property bool ok: false
    property real grabAt: 0
    property int logs: 0
    property var lastGrab: null
    signal closed(bool manual)

    Rectangle { anchors.fill: parent; color: "#000" }

    // The camera only exists while the scanner is on screen. Creating a Camera talks to the Android camera
    // service over binder, and if that service is stuck the call never returns: with the camera created at
    // start-up the whole app froze on the splash screen. Now a stuck camera can only affect the scanner.
    // Camera and viewfinder are created together and the camera is started only after the VideoOutput is
    // attached: the Ubuntu Touch camera backend needs the preview surface before it starts, otherwise the
    // preview stays black ("m_surface is NULL").
    readonly property var cam: camLoader.item ? camLoader.item.camera : null
    readonly property var vo: camLoader.item ? camLoader.item.output : null
    readonly property bool camActive: cam !== null && cam.cameraState === Camera.ActiveState

    // portrait: viewfinder centred with text above/below; landscape: viewfinder left, text and buttons right
    readonly property bool land: width > height

    Item {
        id: box
        width: sp.land ? Math.min(sp.height * 0.78, sp.width * 0.45) : Math.min(sp.width * 0.86, units.gu(42))
        height: width
        x: sp.land ? units.gu(5) : (sp.width - width) / 2
        y: (sp.height - height) / 2
        Loader {
            id: camLoader
            anchors.fill: parent
            active: sp.visible
            sourceComponent: Component {
                Item {
                    property alias camera: camera
                    property alias output: output
                    Camera {
                        id: camera
                        captureMode: Camera.CaptureViewfinder
                        cameraState: Camera.LoadedState
                    }
                    VideoOutput { id: output; anchors.fill: parent; source: camera; fillMode: VideoOutput.PreserveAspectCrop; autoOrientation: true }
                    Timer { interval: 50; running: true; onTriggered: camera.cameraState = Camera.ActiveState }
                }
            }
        }
        Rectangle {
            anchors.fill: parent; color: "transparent"; radius: units.gu(1.5); border.width: units.gu(0.5)
            border.color: sp.ok ? Skin.ok : Skin.accent
            Behavior on border.color { ColorAnimation { duration: 250 } }
        }
        // sweeping scan line
        Rectangle {
            id: scanLine
            x: units.gu(1); width: parent.width - units.gu(2); height: units.gu(0.3); radius: height / 2
            color: sp.ok ? Skin.ok : Skin.accent; opacity: 0.8
            visible: !sp.ok
            SequentialAnimation on y {
                loops: Animation.Infinite; running: sp.visible && !sp.ok
                NumberAnimation { from: units.gu(1); to: box.height - units.gu(1.3); duration: 1500; easing.type: Easing.InOutSine }
                NumberAnimation { from: box.height - units.gu(1.3); to: units.gu(1); duration: 1500; easing.type: Easing.InOutSine }
            }
        }
    }

    Item {
        id: texts
        x: sp.land ? box.x + box.width + units.gu(4) : units.gu(3)
        y: sp.land ? units.gu(4) : 0
        width: sp.land ? sp.width - x - units.gu(4) : sp.width - units.gu(6)
        height: sp.land ? sp.height - units.gu(8) : sp.height

        PLabel {
            id: title
            anchors { horizontalCenter: sp.land ? undefined : parent.horizontalCenter }
            x: 0
            y: sp.land ? units.gu(2) : box.y - height - units.gu(2)
            width: parent.width; horizontalAlignment: sp.land ? Text.AlignLeft : Text.AlignHCenter; wrapMode: Text.Wrap
            text: sp.wantToken ? "Scan the token's QR code" : "Scan the QR code on your PC"; textSize: Label.Large; color: "white"
        }
        PLabel {
            id: hint
            y: sp.land ? title.y + title.height + units.gu(2) : box.y + box.height + units.gu(2)
            width: parent.width; horizontalAlignment: sp.land ? Text.AlignLeft : Text.AlignHCenter; wrapMode: Text.Wrap
            text: sp.msg !== "" ? sp.msg : sp.wantToken ? "In Home Assistant: your profile, Security, Long-lived access tokens, Create token. Point the phone at the QR code it shows." : "Start pcwatch-agent on the PC (it opens the code), then hold the phone steady in front of the screen."
            color: sp.msg === "" ? Skin.sub : (sp.ok ? Skin.ok : Skin.warn)
        }
        Row {
            x: sp.land ? 0 : (parent.width - width) / 2
            y: sp.land ? parent.height - height - units.gu(1) : sp.height - height - units.gu(4)
            spacing: units.gu(1.5)
            PButton { text: "Type it in instead"; tone: "neutral"; onClicked: sp.closed(true) }
            PButton { text: "Cancel"; tone: "danger"; onClicked: sp.closed(false) }
        }
    }

    // ---- frame grab + decode ----
    // viewfinder -> grabToImage (temporary image URL) -> hidden Image -> Canvas pixels -> jsQR (qrworker.js)
    Image {
        id: snap
        visible: false; cache: false; asynchronous: false
        onStatusChanged: {
            if (status === Image.Ready) cv.requestPaint()
            else if (status === Image.Error) { console.log("pcwatch scan: snapshot image failed"); sp.busy = false }
        }
    }
    Canvas {
        id: cv
        width: 320; height: 320; visible: false
        renderTarget: Canvas.Image
        property bool want: false
        onPaint: {
            if (!want || snap.status !== Image.Ready) return
            want = false
            var ctx = getContext("2d")
            var n = width
            ctx.clearRect(0, 0, n, n)
            ctx.drawImage(snap, 0, 0, n, n)
            var d = ctx.getImageData(0, 0, n, n).data
            var grey = new Array(n * n)                          // the green channel is enough
            for (var i = 0; i < n * n; i++) grey[i] = d[i * 4 + 1]
            decoder.sendMessage({ grey: grey, n: n })
        }
    }
    WorkerScript {
        id: decoder
        source: "qrworker.js"
        onMessage: {
            if (messageObject.error !== "") console.log("pcwatch scan: decoder error " + messageObject.error)
            if (sp.logs++ < 4) console.log("pcwatch scan: decode " + (messageObject.text ? "hit" : "none") + " after " + (Date.now() - sp.grabAt) + " ms")
            if (!sp.visible) return                              // cancelled while it was decoding
            if (messageObject.text) sp.found(messageObject.text)
            else sp.busy = false
        }
    }

    function found(text) {
        if (wantToken) {
            if (!/^[\w-]+\.[\w-]+\.[\w-]+$/.test(text)) { msg = "That isn't a Home Assistant token"; ok = false; retryTimer.start(); return }
            mon.cfg.haToken = text
            ok = true; msg = "Token saved"
            closeTimer.start()
            return
        }
        if (mon.parsePairLink(text) === null) {
            msg = "That QR code isn't from PC Watch"
            ok = false
            retryTimer.start()
            return
        }
        ok = true
        msg = "Found it - connecting..."
        mon.applyPairLink(text, function (good, m) {
            ok = good
            msg = m
            if (good) closeTimer.start()
            else retryTimer.start()
        })
    }
    Timer { id: closeTimer; interval: 1300; onTriggered: sp.closed(false) }
    Timer { id: retryTimer; interval: 3000; onTriggered: { sp.msg = ""; sp.ok = false; sp.busy = false } }

    Timer {
        interval: 250; repeat: true
        running: sp.visible && sp.camActive
        onTriggered: {
            if (sp.busy) {   // safety: a grab that never came back must not freeze scanning
                if (sp.msg === "" && Date.now() - sp.grabAt > 3000) sp.busy = false
                return
            }
            sp.busy = true
            sp.grabAt = Date.now()
            if (!sp.vo) { sp.busy = false; return }
            sp.vo.grabToImage(function (res) {
                sp.lastGrab = res
                cv.want = true
                snap.source = res.url
            }, Qt.size(cv.width, cv.height))
        }
    }
    onVisibleChanged: if (visible) { msg = ""; ok = false; busy = false }
}
