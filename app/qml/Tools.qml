import QtQuick 2.12
import "."

// Pomodoro and timer state, shared by the Home tiles and the Today page.
// Lomiri pauses background apps, so both keep the end time and catch up when the app returns.
Item {
    id: tools
    property var mon
    property var link
    property bool work: true
    property bool running: false
    property real pEnd: 0
    property int pSecs: 1500
    property real tEnd: 0
    property int tSecs: 0

    function buzz() { if (mon.buzz) { try { mon.buzz.start() } catch (e) {} } }
    function mmss(s) { var m = Math.floor(s / 60), r = s % 60; return m + ":" + (r < 10 ? "0" : "") + r }
    function tick() {
        if (running) {
            pSecs = Math.max(0, Math.round((pEnd - Date.now()) / 1000))
            if (pSecs === 0) { running = false; work = !work; pSecs = work ? 1500 : 300; buzz(); link.say(work ? "Break over" : "Time for a break") }
        }
        if (tEnd !== 0) {
            tSecs = Math.max(0, Math.round((tEnd - Date.now()) / 1000))
            if (tSecs === 0) { tEnd = 0; buzz(); link.say("Timer finished") }
        }
    }
    function togglePomo() { if (running) { tick(); running = false } else { pEnd = Date.now() + pSecs * 1000; running = true } }
    function resetPomo() { running = false; work = true; pSecs = 1500 }
    function addTimer(min) { tEnd = (tEnd || Date.now()) + min * 60000; tick() }
    function stopTimer() { tEnd = 0; tSecs = 0 }

    Timer { interval: 1000; repeat: true; running: tools.mon.appActive; triggeredOnStart: true; onTriggered: tools.tick() }
}
