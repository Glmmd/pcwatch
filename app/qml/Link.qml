import QtQuick 2.12
import "Crypto.js" as C
import "."

// Encrypted connection to the agent: deck, sound, media and the Claude Code panel.
Item {
    id: link
    property var mon
    property var state_: null        // last reply from the PC
    property bool ok: false
    property string problem: ""
    property string toast: ""
    property real offset: 0          // PC clock minus phone clock, seconds
    readonly property bool paired: mon.cfg.key.length === 64 && mon.cfg.host !== ""
    readonly property var claude: state_ ? state_.claude : null
    readonly property var audio: state_ ? state_.audio : null
    readonly property var media: state_ ? state_.media : null
    readonly property var deck: state_ ? state_.deck : []
    readonly property var prompts: claude ? claude.prompts : []
    property var seen: ({})          // session id -> last state, to buzz on changes
    property int seenPrompts: 0
    property var pcWaits: []         // sessions with a question or plan that only the PC can answer
    property var pcKnown: ({})       // their ids, to buzz once each
    property var pcHidden: ({})      // ids dismissed on the phone
    property bool polling: false
    property var mixer: []
    property string art: ""          // picture of what is playing, "" = none
    property string artId: ""
    property string artAsked: ""
    property var screens: null       // monitors and their brightness, once asked for
    property bool screensOld: false  // the agent is too old to list them
    property var allNotes: []
    // what was cleared stays cleared on this phone (nothing is removed on the PC)
    readonly property var notes: {
        var cut = mon.cfg.notesCleared, gone = mon.cfg.notesGone.split(",")
        return allNotes.filter(function (n) { return n.at > cut && gone.indexOf(n.id + "@" + n.at) < 0 })
    }
    function clearNotes() {
        var top = mon.cfg.notesCleared
        for (var i = 0; i < allNotes.length; i++) top = Math.max(top, allNotes[i].at)
        mon.cfg.notesCleared = top; mon.cfg.notesGone = ""
    }
    function dismissNote(n) {
        var l = mon.cfg.notesGone === "" ? [] : mon.cfg.notesGone.split(",")
        l.push(n.id + "@" + n.at)
        mon.cfg.notesGone = l.slice(-40).join(",")
    }
    property bool notesOn: false
    property string notesError: ""
    property real noteSeq: -1
    property real newestNote: -1     // to announce only what arrives while connected
    property bool probing: false
    property int gen: 0              // bumps on every command, so an older poll can't undo its effect

    property var ch: null
    property string chKey: ""
    function channel() {
        if (chKey !== mon.cfg.key) { chKey = mon.cfg.key; ch = C.channel(chKey) }
        return ch
    }

    function call(req, done, retried, probe) {
        if (!paired) return
        var c = channel()
        var e = C.seal(c, req, Math.round(Date.now() / 1000 + offset))
        var x = new XMLHttpRequest()
        var host = probe || mon.host, sent = gen
        // other commands (reading monitors, for one) can take the PC a while
        var limit = probe ? 1500 : req.op !== "state" ? 10000 : host !== mon.cfg.host ? 2500 : 5000
        var finished = false
        function finish(status, text) {
            if (finished) return
            finished = true
            var o = null
            try { o = JSON.parse(text) } catch (err) {}
            if (status === 409 && o && o.now && !retried) {   // clocks differ: adopt the PC's and try once more
                offset = o.now - Date.now() / 1000
                call(req, done, true, probe)
                return
            }
            var r = status === 200 ? C.open(c, o, e.n) : null
            if (probe) {                     // only a genuine, signed reply switches to the cable
                if (r) mon.cfg.usbHost = probe
                if (done) done(r)
                return
            }
            if (r) { ok = true; problem = ""; take(r, sent) }
            else {
                if (status === 0 && host !== mon.cfg.host) mon.cfg.usbHost = ""
                ok = false
                problem = status === 401 ? "The PC refused this phone - scan the QR code again"
                        : status === 404 ? "The agent on the PC is an old version"
                        : status === 0 ? "Can't reach the PC" : "Bad reply from the PC"
            }
            if (done) done(r)
        }
        x.onreadystatechange = function () { if (x.readyState === 4) finish(x.status, x.responseText) }
        x.open("POST", "http://" + host + ":" + mon.cfg.port + "/api/s")
        x.send(JSON.stringify(e))
        dog.watch(x, limit, function () { finish(0, ""); x.abort() })
    }

    Watchdog { id: dog }

    function take(r, sent) {
        if (sent !== gen && state_) { r.media = state_.media; r.audio = state_.audio }
        if (r.screens && sent === gen) screens = r.screens
        state_ = r
        takeArt(r)
        if (r.mixer) mixer = r.mixer
        if (r.notes) takeNotes(r.notes)
        if (r.notifications) {
            notesOn = r.notifications.on; notesError = r.notifications.error
            if (!notesOn) { allNotes = []; noteSeq = -1; newestNote = -1 }
            else if (r.notifications.seq !== noteSeq && !r.notes) { noteSeq = r.notifications.seq; call({ op: "notes" }) }
        }
        if (r.addrs) rememberAddrs(r.addrs)
        var buzz = false, list = r.claude.sessions, now = {}
        var waits = [], known = {}, hidden = {}, newWait = null
        for (var i = 0; i < list.length; i++) {
            var s = list[i], old = seen[s.id]
            now[s.id] = s.state
            if (s.state === "waiting" && (s.tool === "AskUserQuestion" || s.tool === "ExitPlanMode")) {
                waits.push(s)
                known[s.id] = true
                if (pcHidden[s.id]) hidden[s.id] = true
                if (!pcKnown[s.id]) newWait = s
            } else if (old === "working" && (s.state === "done" || s.state === "waiting")) {
                buzz = true
                say(s.project + (s.state === "done" ? " finished" : " is waiting for you"))
            }
        }
        seen = now
        pcKnown = known; pcHidden = hidden; pcWaits = waits
        if (newWait) {
            buzz = true
            say("Claude is waiting on the PC")
            if (!mon.appActive) comeForward()
        }
        var busy = r.claude.prompts.length > 0
        for (var k = 0; k < list.length; k++) if (list[k].state === "working") busy = true
        mon.keepAwake = busy
        var asked = r.claude.prompts.length > seenPrompts
        if (asked) {
            buzz = true
            if (!mon.appActive) comeForward()
        }
        seenPrompts = r.claude.prompts.length
        if (buzz && mon.cfg.vibrate && mon.buzz) { try { mon.buzz.start() } catch (e) {} }
        if (asked || newWait) Sfx.play("prompt")
        else if (buzz) Sfx.play("done")
    }

    // The PC only lists the cable's address while the cable is in. Keep the last few, or the cable
    // could only ever be found again by asking over Wi-Fi.
    function rememberAddrs(now) {
        var old = mon.cfg.addrs.split(",").filter(function (h) { return /^10\.15\.19\.\d+$/.test(h) && now.indexOf(h) < 0 })
        var a = now.concat(old.slice(0, 4)).join(",")
        if (mon.cfg.addrs !== a) mon.cfg.addrs = a
    }

    // The picture is big, so it is fetched once per id rather than sent with every poll.
    function takeArt(r) {
        if (r.art) { artId = r.art.id; art = r.art.data }
        var want = (r.media && r.media.ok && r.media.art) || ""
        if (want === "") { art = ""; artId = ""; artAsked = "" }
        else if (want !== artId && want !== artAsked) {
            artAsked = want
            call({ op: "art" }, function (a) { if (!a) artAsked = "" })
        }
    }

    // Ask the system to show this app (it is already running, so it is only brought to the front).
    function comeForward() {
        console.log("pcwatch: coming to the front for Claude")
        Qt.openUrlExternally("appid://pcwatch.mojito/pcwatch/current-user-version")
    }

    function hideWait(id) {
        var h = {}, k
        for (k in pcHidden) h[k] = pcHidden[k]
        h[id] = true
        pcHidden = h
    }

    function say(t) { toast = t; toastTimer.restart() }
    Timer { id: toastTimer; interval: 4000; onTriggered: link.toast = "" }

    function takeNotes(l) {
        var top = 0, fresh = null
        for (var i = 0; i < l.length; i++) {
            top = Math.max(top, l[i].at)
            if (newestNote >= 0 && l[i].at > newestNote && !fresh) fresh = l[i]
        }
        allNotes = l
        if (l.length > 0 || newestNote >= 0 || noteSeq > 0) newestNote = Math.max(newestNote, top)
        if (fresh) {
            say(fresh.app + ": " + fresh.title)
            Sfx.play("notify")
            if (mon.cfg.vibrate && mon.buzz) { try { mon.buzz.start() } catch (e) {} }
        }
    }

    function readScreens() {
        call({ op: "screens" }, function (r) { if (r) screensOld = !r.screens })
    }

    // show the expected result at once; the PC's reply confirms it
    function guess(op, id, value) {
        if (op === "bright" && screens) {
            screens = screens.map(function (s) { return s.id === id ? { id: s.id, name: s.name, level: value } : s })
            return
        }
        if (!state_) return
        var c = {}, k
        for (k in state_) c[k] = state_[k]
        var m = {}, a = {}
        for (k in state_.media) m[k] = state_.media[k]
        for (k in state_.audio) a[k] = state_.audio[k]
        if (op === "media" && id === "playpause") m.playing = !m.playing
        else if (op === "mute") a.muted = !a.muted
        else if (op === "micmute") a.micMuted = !a.micMuted
        else if (op === "volume") a.volume = value
        else if (op === "seek") m.pos = value
        else return
        c.media = m; c.audio = a
        state_ = c
    }

    function act(op, id, value, allow) {
        gen++
        guess(op, id, value)
        call({ op: op, id: id || "", value: value || 0, allow: allow === true }, function (r) {
            if (!r) say(problem)
            else if (r.error !== "") say(r.error)
        })
    }

    Timer {
        // Also while in the background (slower), so a Claude prompt is noticed; that needs the
        // phone to exempt the app from being paused.
        interval: link.mon.appActive ? 1000 : 3000; repeat: true; triggeredOnStart: true
        running: link.paired
        onTriggered: {
            if (link.polling) return
            link.polling = true
            link.call({ op: "state" }, function () { link.polling = false })
        }
    }

    // While on Wi-Fi, look for the PC on the USB cable (the phone's USB network is 10.15.19.x).
    Timer {
        interval: link.mon.appActive ? 5000 : 15000; repeat: true; triggeredOnStart: true
        running: link.paired && !link.mon.usb
        onTriggered: {
            if (link.probing) return
            var l = link.mon.cfg.addrs.split(",").filter(function (h) { return /^10\.15\.19\.\d+$/.test(h) })
            if (l.length === 0) return
            link.probing = true
            var left = l.length
            l.forEach(function (h) { link.call({ op: "state" }, function () { if (--left === 0) link.probing = false }, false, h) })
        }
    }
}
