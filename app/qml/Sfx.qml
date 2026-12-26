pragma Singleton
import QtQuick 2.12

// The app's sounds. The players are created at run time so a missing audio module can't break the app.
Item {
    id: sfx
    property bool on: true       // event sounds and clicks
    property bool taps: true     // clicks on buttons
    property var players: ({})

    function load(name) {
        if (players[name] === undefined) {
            try {
                players[name] = Qt.createQmlObject('import QtMultimedia 5.12; SoundEffect { source: "'
                    + Qt.resolvedUrl("../assets/sounds/" + name + ".wav") + '" }', sfx, name)
            } catch (e) { console.log("pcwatch: no sound: " + e); players[name] = null }
        }
        return players[name]
    }
    // always: played even with app sounds off (the motion alert has its own switch)
    function play(name, always) {
        if (!on && !always) return
        var p = load(name)
        if (p) p.play()
    }
    function tap() { if (taps) play("tap") }

    Component.onCompleted: ["tap", "done", "prompt", "notify", "warn", "alert"].forEach(load)
}
