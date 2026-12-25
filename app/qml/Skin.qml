pragma Singleton
import QtQuick 2.12
import Lomiri.Components 1.3

// Visual styles. `style` is set from the saved setting by Monitor.qml.
//   panel  - near-black, soft translucent tiles, teal accent (default)
//   cyber  - AMOLED black, thin neon borders, monospaced text, cyan/amber/green accents, dense
//   glossy - dark steel panels, metallic gradient buttons with a shine
//   glass  - translucent frosted panels, violet accent
//   flat   - plain flat panels
QtObject {
    id: skin
    property string style: "panel"
    readonly property bool panel: style === "panel"
    readonly property bool cyber: style === "cyber"
    readonly property bool glossy: style === "glossy"
    readonly property bool glass: style === "glass"
    readonly property bool flat: !cyber && !glossy && !glass && !panel
    readonly property bool plain: cyber || flat || panel          // no gradients / shine

    readonly property string fontFamily: cyber ? "Ubuntu Sans Mono" : ""
    readonly property real dense: cyber ? 0.78 : 1.0      // spacing multiplier

    readonly property color bg0: panel ? "#06080b" : cyber ? "#000000" : glossy ? "#080e1a" : glass ? "#0a0b1e" : "#0f172a"
    readonly property color bg1: panel ? "#06080b" : cyber ? "#000000" : glossy ? "#17243d" : glass ? "#26124a" : "#0f172a"

    readonly property color cardTop: panel ? "#11151b" : cyber ? "#07090c" : glossy ? "#34456a" : glass ? Qt.rgba(1, 1, 1, 0.13) : "#1e293b"
    readonly property color cardBot: panel ? "#0d1015" : cyber ? "#07090c" : glossy ? "#172238" : glass ? Qt.rgba(1, 1, 1, 0.04) : "#1e293b"
    readonly property color cardBorder: panel ? Qt.rgba(1, 1, 1, 0.09) : cyber ? "#1b3a44" : glossy ? "#5d739c" : glass ? Qt.rgba(1, 1, 1, 0.28) : "#2b3a52"
    readonly property real shineAlpha: glossy ? 0.17 : glass ? 0.10 : 0.0
    readonly property real radius: panel ? units.gu(1.8) : cyber ? units.gu(0.7) : flat ? units.gu(1.2) : units.gu(1.6)

    readonly property color accent: panel ? "#2dd4bf" : cyber ? "#00e5ff" : glass ? "#a78bfa" : "#38bdf8"
    readonly property color accent2: panel ? "#a78bfa" : cyber ? "#ffb300" : glass ? "#f0abfc" : "#7dd3fc"
    readonly property color text: panel ? "#eef2f6" : cyber ? "#d6f3f7" : "#e8eef9"
    readonly property color sub: panel ? "#8a94a3" : cyber ? "#5f8791" : "#9fb0cc"
    readonly property color ok: panel ? "#22c55e" : cyber ? "#39ff88" : "#4ade80"
    readonly property color warn: panel ? "#f59e0b" : cyber ? "#ffb300" : "#fbbf24"
    readonly property color bad: panel ? "#ef4444" : cyber ? "#ff4d6d" : "#f87171"
    readonly property color track: panel ? Qt.rgba(1, 1, 1, 0.08) : cyber ? "#0e1a1f" : glossy ? "#0c1424" : glass ? Qt.rgba(0, 0, 0, 0.35) : "#334155"
    readonly property color bar: panel ? "#0b0e12" : cyber ? "#000000" : glossy ? "#111b2e" : glass ? "#120a28" : "#111c33"

    // button base colours per tone
    function toneColor(tone) {
        if (panel) return tone === "danger" ? "#ef4444" : tone === "neutral" ? "#2a313b" : "#0f9e8e"
        if (cyber) return tone === "danger" ? "#ff4d6d" : tone === "neutral" ? "#5f8791" : "#00e5ff"
        if (tone === "danger") return "#c2413b"
        if (tone === "neutral") return glass ? "#6d5fa8" : "#5b6f93"
        return glass ? "#8b5cf6" : "#1d8fd6"
    }
    readonly property int fast: 160
    readonly property int smooth: 650
}
