import QtQuick 2.12
import Lomiri.Components 1.3
import "."

// What each deck button is called, looks like and does. Used by the Deck page and by buttons placed on Home.
Item {
    id: d
    visible: false
    property var link
    property string confirmId: ""
    signal open(string what)
    readonly property var a: link.audio
    readonly property var m: link.media

    readonly property var builtins: ["playpause", "mute", "micmute", "prev", "next", "voldown", "volup", "apps", "restart", "shutdown"]
    readonly property var icons: ({ browser: "stock_website", terminal: "terminal-app-symbolic", files: "document-open", editor: "compose",
        desktop: "computer-symbolic", copy: "edit-copy", paste: "edit-paste", lock: "system-lock-screen", sleep: "system-suspend" })
    readonly property var typeIcons: ({ app: "view-grid-symbolic", url: "stock_website", keys: "input-keyboard-symbolic", lock: "system-lock-screen", sleep: "system-suspend" })

    function shortcut(s) { return { kind: "run", id: s.id, type: s.type, label: s.label, color: s.color, icon: s.icon, confirm: s.confirm } }
    function label(k) {
        if (k.kind === "run") return confirmId === k.id ? "Tap again" : k.label
        if (k.kind === "playpause") return m && m.playing ? "Pause" : "Play"
        if (k.kind === "apps") return "App volumes"
        if (k.kind === "restart") return confirmId === k.kind ? "Tap again" : "Restart PC"
        if (k.kind === "shutdown") return confirmId === k.kind ? "Tap again" : "Shut down"
        if (k.kind === "mute") return a && a.muted ? "Unmute" : "Mute"
        if (k.kind === "micmute") return a && a.micMuted ? "Mic off" : "Mic on"
        if (k.kind === "voldown") return "Quieter"
        if (k.kind === "volup") return "Louder" + (a && a.ok ? "  " + a.volume + "%" : "")
        return k.kind === "prev" ? "Previous" : "Next"
    }
    function iconOf(k) {
        if (k.kind === "run") return k.icon || icons[k.id] || typeIcons[k.type] || "view-grid-symbolic"
        if (k.kind === "apps") return "view-list-symbolic"
        if (k.kind === "restart") return "reload"
        if (k.kind === "shutdown") return "system-shutdown"
        if (k.kind === "playpause") return m && m.playing ? "media-playback-pause" : "media-playback-start"
        if (k.kind === "mute") return a && a.muted ? "audio-volume-muted" : "audio-volume-high"
        if (k.kind === "micmute") return a && a.micMuted ? "microphone-mute" : "microphone"
        if (k.kind === "voldown") return "audio-volume-low"
        if (k.kind === "volup") return "audio-volume-high"
        return k.kind === "prev" ? "media-skip-backward" : "media-skip-forward"
    }
    function tintOf(k) {
        if (k.kind === "run") return k.color !== "" ? k.color : Skin.accent
        if (k.kind === "mute") return "#f59e0b"
        if (k.kind === "micmute" || k.kind === "shutdown") return "#ef4444"
        if (k.kind === "restart") return "#fb923c"
        return "#a78bfa"
    }
    function isActive(k) {
        return confirmId !== "" && (confirmId === k.id || confirmId === k.kind)
            || (k.kind === "mute" && a !== null && a.muted) || (k.kind === "micmute" && a !== null && a.micMuted)
    }
    function press(k) {
        if (k.kind === "apps") open("mixer")
        else if (k.kind === "restart" || k.kind === "shutdown") {
            // always two taps
            if (confirmId !== k.kind) { confirmId = k.kind; cancel.restart(); return }
            confirmId = ""
            link.act("power", k.kind)
        } else if (k.kind === "run") {
            if (k.confirm && confirmId !== k.id) { confirmId = k.id; cancel.restart(); return }
            confirmId = ""
            link.act("run", k.id)
        } else if (k.kind === "playpause" || k.kind === "prev" || k.kind === "next") link.act("media", k.kind)
        else if (k.kind === "voldown" || k.kind === "volup") { if (a && a.ok) link.act("volume", "", Math.max(0, Math.min(100, a.volume + (k.kind === "volup" ? 5 : -5)))) }
        else link.act(k.kind)
    }
    Timer { id: cancel; interval: 3000; onTriggered: d.confirmId = "" }
}
