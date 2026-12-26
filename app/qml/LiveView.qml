import QtQuick 2.12
import QtWebEngine 1.10

// Live video from the camera, in a web view because WebRTC lives there. Loaded only when needed.
Item {
    id: l
    property var ha
    property bool playing: false
    property string failed: ""
    property bool sound: false
    onSoundChanged: web.runJavaScript("setSound(" + (sound ? "true" : "false") + ")")

    WebEngineView {
        id: web
        anchors.fill: parent
        backgroundColor: "black"
        profile: WebEngineProfile { offTheRecord: true }   // nothing of the camera is kept on the phone
        settings.playbackRequiresUserGesture: false
        url: Qt.resolvedUrl("../assets/live.html")
        onLoadingChanged: {
            if (loadRequest.status === WebEngineView.LoadFailedStatus) l.failed = "the video page did not load"
            if (loadRequest.status !== WebEngineView.LoadSucceededStatus) return
            // the token goes to the page directly, never into an address
            runJavaScript("start(" + JSON.stringify({ url: l.ha.baseUrl().replace(/^http/i, "ws") + "/api/websocket",
                                                      token: l.ha.cfg.haToken, entity: l.ha.cfg.haCamera }) + ")")
        }
        onTitleChanged: {
            if (title === "playing") l.playing = true
            else if (title.indexOf("failed: ") === 0) { l.playing = false; l.failed = title.substring(8) }
        }
        onJavaScriptConsoleMessage: if (message.indexOf("live ") === 0) console.log(message)
        onRenderProcessTerminated: { l.playing = false; l.failed = "the web engine stopped" }
    }
    Timer { interval: 12000; running: !l.playing && l.failed === ""; onTriggered: l.failed = "no video arrived" }
}
