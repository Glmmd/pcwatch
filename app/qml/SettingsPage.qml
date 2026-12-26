import QtQuick 2.12
import Lomiri.Components 1.3
import "."

Flickable {
    id: fl
    property var mon
    signal scanRequested()
    signal tokenScanRequested()
    property var ha

    readonly property real gap: units.gu(1.2)
    readonly property int cols: width > units.gu(62) ? 2 : 1
    readonly property real colW: (width - gap * (cols + 1)) / cols

    contentHeight: grid.height + units.gu(4)
    clip: true
    boundsBehavior: Flickable.StopAtBounds

    property var casa
    property string testMsg: ""
    property bool testOk: false
    property string casaMsg: ""
    property bool casaOk: false

    // one labelled slider that writes back only when the user moves it
    component Limit: Column {
        id: lim
        property string label
        property string unit: ""
        property int from: 0
        property int to: 100
        property int current: 0
        signal changed(int v)
        width: parent.width
        spacing: units.gu(0.3)
        Item {
            width: parent.width; height: ll.height
            PLabel { id: ll; text: lim.label; color: Skin.text }
            PLabel { anchors.right: parent.right; text: sl.value + lim.unit; color: Skin.accent }
        }
        Slider {
            id: sl
            width: parent.width
            minimumValue: lim.from; maximumValue: lim.to; live: true
            property bool ready: false
            Component.onCompleted: { value = lim.current; ready = true }
            onValueChanged: if (ready) lim.changed(Math.round(value))
            function formatValue(v) { return Math.round(v) }
        }
    }

    // one on/off row
    component Toggle: Row {
        id: tg
        property string label
        property bool value: false
        signal toggled(bool v)
        width: parent.width
        PLabel { width: parent.width - sw.width; anchors.verticalCenter: parent.verticalCenter; text: tg.label; color: Skin.text; wrapMode: Text.Wrap }
        Switch { id: sw; checked: tg.value; onCheckedChanged: if (checked !== tg.value) tg.toggled(checked) }
    }

    Flow {
        id: grid
        x: fl.gap; y: fl.gap
        width: fl.width - fl.gap * 2
        spacing: fl.gap

        Column {
            width: fl.colW; spacing: fl.gap

            Card {
                title: "Look"
                PLabel { width: parent.width; wrapMode: Text.Wrap; color: Skin.sub; textSize: Label.Small; text: "Pick a style - it applies instantly." }
                Flow {
                    width: parent.width
                    spacing: units.gu(1)
                    PButton { small: true; text: "Panel"; tone: mon.cfg.style === "panel" ? "primary" : "neutral"; onClicked: mon.cfg.style = "panel" }
                    PButton { small: true; text: "Cyber"; tone: mon.cfg.style === "cyber" ? "primary" : "neutral"; onClicked: mon.cfg.style = "cyber" }
                    PButton { small: true; text: "Glossy"; tone: mon.cfg.style === "glossy" ? "primary" : "neutral"; onClicked: mon.cfg.style = "glossy" }
                    PButton { small: true; text: "Glass"; tone: mon.cfg.style === "glass" ? "primary" : "neutral"; onClicked: mon.cfg.style = "glass" }
                    PButton { small: true; text: "Flat"; tone: mon.cfg.style === "flat" ? "primary" : "neutral"; onClicked: mon.cfg.style = "flat" }
                }
                Toggle { label: "Hide the phone's top bar"; value: mon.cfg.fullScreen; onToggled: mon.cfg.fullScreen = v }
            }

            Card {
                title: "Sounds"
                Toggle { label: "App sounds"; value: mon.cfg.sounds; onToggled: mon.cfg.sounds = v }
                Toggle { label: "Click on buttons"; value: mon.cfg.tapSounds; onToggled: mon.cfg.tapSounds = v }
                PLabel { width: parent.width; wrapMode: Text.Wrap; color: Skin.sub; textSize: Label.Small; text: "Loudness follows the phone's media volume." }
            }

            Card {
                title: "Camera (Home Assistant)"
                PLabel { text: "Address"; color: Skin.text }
                TextField {
                    width: parent.width
                    text: mon.cfg.haHost
                    placeholderText: "192.168.1.10:8123"
                    inputMethodHints: Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase | Qt.ImhUrlCharactersOnly
                    onTextChanged: if (text.trim() !== mon.cfg.haHost) mon.cfg.haHost = text.trim()
                }
                PLabel { text: "Long-lived access token"; color: Skin.text }
                TextField {
                    width: parent.width
                    text: mon.cfg.haToken
                    echoMode: TextInput.Password
                    inputMethodHints: Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase | Qt.ImhSensitiveData
                    onTextChanged: if (text.trim() !== mon.cfg.haToken) mon.cfg.haToken = text.trim()
                }
                Flow {
                    width: parent.width; spacing: units.gu(1)
                    PButton { small: true; tone: "neutral"; text: "Scan token QR"; onClicked: fl.tokenScanRequested() }
                    PButton { small: true; text: "Find cameras"; enabled: fl.ha.configured; onClicked: fl.ha.discover() }
                }
                PLabel { visible: fl.ha.problem !== ""; text: fl.ha.problem; width: parent.width; wrapMode: Text.Wrap; color: Skin.warn }
                PLabel { visible: mon.cfg.haCamera !== ""; width: parent.width; wrapMode: Text.Wrap; color: Skin.sub; textSize: Label.Small; text: "Camera: " + mon.cfg.haCamera }
                Flow {
                    width: parent.width; spacing: units.gu(1)
                    Repeater {
                        model: fl.ha.cameras
                        delegate: PButton { small: true; text: modelData.name; tone: mon.cfg.haCamera === modelData.id ? "primary" : "neutral"; onClicked: mon.cfg.haCamera = modelData.id }
                    }
                }
                PLabel { visible: mon.cfg.haMotion !== ""; width: parent.width; wrapMode: Text.Wrap; color: Skin.sub; textSize: Label.Small; text: "Motion sensor: " + mon.cfg.haMotion }
                Flow {
                    width: parent.width; spacing: units.gu(1)
                    Repeater {
                        model: fl.ha.sensors
                        delegate: PButton { small: true; text: modelData.name; tone: mon.cfg.haMotion === modelData.id ? "primary" : "neutral"; onClicked: mon.cfg.haMotion = modelData.id }
                    }
                }
                Toggle { label: "Live video in full screen"; value: mon.cfg.haLive; onToggled: mon.cfg.haLive = v }
                Toggle { label: "Alert on motion (red edges)"; value: mon.cfg.motionAlert; onToggled: mon.cfg.motionAlert = v }
                Toggle { label: "Alert sound"; value: mon.cfg.motionSound; onToggled: mon.cfg.motionSound = v }
                Toggle { label: "Alert vibration"; value: mon.cfg.motionVibrate; onToggled: mon.cfg.motionVibrate = v }
            }

            Card {
                title: "Night clock"
                PLabel { width: parent.width; wrapMode: Text.Wrap; color: Skin.sub; textSize: Label.Small; text: "A dim clock on black. It keeps the screen on while it shows; tap it to use the app." }
                Flow {
                    width: parent.width; spacing: units.gu(1)
                    PButton { small: true; text: mon.cfg.night ? "At night: on" : "At night: off"; tone: mon.cfg.night ? "primary" : "neutral"; onClicked: mon.cfg.night = !mon.cfg.night }
                    PButton { small: true; text: mon.cfg.nightLocked ? "When PC locked: on" : "When PC locked: off"; tone: mon.cfg.nightLocked ? "primary" : "neutral"; onClicked: mon.cfg.nightLocked = !mon.cfg.nightLocked }
                }
                Flow {
                    visible: mon.cfg.night
                    width: parent.width; spacing: units.gu(1)
                    PButton { small: true; tone: "neutral"; text: "From " + mon.cfg.nightFrom + ":00"; onClicked: mon.cfg.nightFrom = (mon.cfg.nightFrom + 1) % 24 }
                    PButton { small: true; tone: "neutral"; text: "Until " + mon.cfg.nightTo + ":00"; onClicked: mon.cfg.nightTo = (mon.cfg.nightTo + 1) % 24 }
                }
                PLabel { visible: mon.cfg.night; text: "Tap an hour to move it forward."; color: Skin.sub; textSize: Label.XSmall }
            }

            Card {
                title: "Quick pairing"
                PLabel {
                    width: parent.width; wrapMode: Text.Wrap; color: Skin.sub; textSize: Label.Small
                    text: "Run pcwatch-agent on the PC - it opens a QR code. Scan it here and the address and token are filled in for you."
                }
                PButton { text: "Scan QR from PC"; onClicked: fl.scanRequested() }
                PLabel { text: "...or paste the pairing link"; color: Skin.text; textSize: Label.Small }
                TextField {
                    width: parent.width
                    placeholderText: "pcwatch://pair?..."
                    inputMethodHints: Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase | Qt.ImhUrlCharactersOnly
                    onTextChanged: if (text.indexOf("pcwatch://pair?") === 0) {
                        var t = text; text = ""
                        fl.testMsg = "Connecting..."; fl.testOk = false
                        mon.applyPairLink(t, function (ok, m) { fl.testOk = ok; fl.testMsg = m })
                    }
                }
            }

            Card {
                title: "Your computer"
                note: mon.cfg.name
                PLabel {
                    visible: mon.cfg.alt.indexOf(",") > 0
                    width: parent.width; wrapMode: Text.Wrap; color: Skin.sub; textSize: Label.Small
                    text: "Remembered addresses: " + mon.cfg.alt.replace(/,/g, ", ") + " (the app switches by itself if the PC's address changes)"
                }
                PLabel { text: "Address (IP or name)"; color: Skin.text }
                TextField {
                    width: parent.width
                    text: mon.cfg.host
                    placeholderText: "192.168.1.21"
                    inputMethodHints: Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase | Qt.ImhUrlCharactersOnly
                    onTextChanged: { if (text.trim() !== mon.cfg.host) { mon.cfg.host = text.trim(); mon.cfg.alt = "" } }
                }
                PLabel { text: "Port"; color: Skin.text }
                TextField {
                    width: parent.width
                    text: mon.cfg.port
                    inputMethodHints: Qt.ImhDigitsOnly
                    onTextChanged: { var p = parseInt(text); if (p > 0 && p < 65536) mon.cfg.port = p }
                }
                PLabel { text: "Pairing token"; color: Skin.text }
                TextField {
                    width: parent.width
                    text: mon.cfg.token
                    placeholderText: "10 characters shown by the agent"
                    inputMethodHints: Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase | Qt.ImhSensitiveData
                    onTextChanged: mon.cfg.token = text.trim().toLowerCase()
                }
                PButton {
                    text: "Test connection"
                    onClicked: { fl.testMsg = "Testing..."; fl.testOk = false; mon.test(function (ok, msg) { fl.testOk = ok; fl.testMsg = msg; if (ok) mon.poll() }) }
                }
                PLabel { visible: fl.testMsg !== ""; text: fl.testMsg; width: parent.width; wrapMode: Text.Wrap; color: fl.testOk ? Skin.ok : Skin.bad }
            }
        }

        Column {
            width: fl.colW; spacing: fl.gap

            Card {
                title: "Home server (CasaOS)"
                PLabel {
                    width: parent.width; wrapMode: Text.Wrap; color: Skin.sub; textSize: Label.Small
                    text: "Shown on the Server tab. The login is saved on this phone only and is used just to read the server's status."
                }
                PLabel { text: "Address (IP or name)"; color: Skin.text }
                TextField {
                    width: parent.width
                    text: mon.cfg.casaHost
                    placeholderText: "192.168.1.30"
                    inputMethodHints: Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase | Qt.ImhUrlCharactersOnly
                    onTextChanged: if (text.trim() !== mon.cfg.casaHost) mon.cfg.casaHost = text.trim()
                }
                PLabel { text: "Username"; color: Skin.text }
                TextField {
                    width: parent.width
                    text: mon.cfg.casaUser
                    inputMethodHints: Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
                    onTextChanged: if (text.trim() !== mon.cfg.casaUser) mon.cfg.casaUser = text.trim()
                }
                PLabel { text: "Password"; color: Skin.text }
                TextField {
                    width: parent.width
                    text: mon.cfg.casaPass
                    echoMode: TextInput.Password
                    inputMethodHints: Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase | Qt.ImhSensitiveData
                    onTextChanged: if (text !== mon.cfg.casaPass) mon.cfg.casaPass = text
                }
                PButton {
                    text: "Test connection"
                    onClicked: { fl.casaMsg = "Testing..."; fl.casaOk = false; casa.test(function (ok, msg) { fl.casaOk = ok; fl.casaMsg = msg }) }
                }
                PLabel { visible: fl.casaMsg !== ""; text: fl.casaMsg; width: parent.width; wrapMode: Text.Wrap; color: fl.casaOk ? Skin.ok : Skin.bad }
            }

            Card {
                title: "Update speed"
                Limit { label: "Refresh every"; unit: " s"; from: 1; to: 10; current: mon.cfg.interval; onChanged: mon.cfg.interval = v }
                PLabel {
                    width: parent.width; wrapMode: Text.Wrap; color: Skin.sub; textSize: Label.Small
                    text: "The PC only does work while this app is open and asking, so a slower refresh costs the PC even less."
                }
            }

            Card {
                title: "Alerts"
                Toggle { label: "Alerts on"; value: mon.cfg.alertsOn; onToggled: mon.cfg.alertsOn = v }
                Toggle { label: "Vibrate"; value: mon.cfg.vibrate; onToggled: mon.cfg.vibrate = v }
                Toggle { label: "Keep screen on while open"; value: mon.cfg.keepOn; onToggled: mon.cfg.keepOn = v }
                Limit { label: "CPU above"; unit: "%"; from: 50; to: 100; current: mon.cfg.cpuLimit; onChanged: mon.cfg.cpuLimit = v }
                Limit { label: "Memory above"; unit: "%"; from: 50; to: 100; current: mon.cfg.memLimit; onChanged: mon.cfg.memLimit = v }
                Limit { label: "Temperature above"; unit: "°C"; from: 50; to: 105; current: mon.cfg.tempLimit; onChanged: mon.cfg.tempLimit = v }
                Limit { label: "Disk fuller than"; unit: "%"; from: 50; to: 100; current: mon.cfg.diskLimit; onChanged: mon.cfg.diskLimit = v }
                Limit { label: "PC battery below"; unit: "%"; from: 5; to: 50; current: mon.cfg.batLimit; onChanged: mon.cfg.batLimit = v }
                PLabel {
                    width: parent.width; wrapMode: Text.Wrap; color: Skin.sub; textSize: Label.Small
                    text: "An alert fires after the value stays over its limit for 3 refreshes in a row, plus when the PC stops answering or a fan reads 0 RPM while the PC is warm."
                }
            }
        }
    }
}
