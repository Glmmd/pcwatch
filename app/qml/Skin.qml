pragma Singleton
import QtQuick 2.12
import Lomiri.Components 1.3

// Visual styles. `style` is set from the saved setting by Monitor.qml.
//   cyber  - AMOLED black, thin neon borders, monospaced text, cyan/amber/green accents, dense
//   glossy - dark steel panels, metallic gradient buttons with a shine
//   glass  - translucent frosted panels, violet accent
//   flat   - plain flat panels
QtObject {
    id: skin
    property string style: "cyber"
    readonly property bool cyber: style === "cyber"
    readonly property bool glossy: style === "glossy"
    readonly property bool glass: style === "glass"
    readonly property bool flat: !cyber && !glossy && !glass
    readonly property bool plain: cyber || flat          // no gradients / shine

    readonly property string fontFamily: cyber ? "Ubuntu Sans Mono" : ""
    readonly property real dense: cyber ? 0.78 : 1.0      // spacing multiplier

    readonly property color bg0: cyber ? "#000000" : glossy ? "#080e1a" : glass ? "#0a0b1e" : "#0f172a"
    readonly property color bg1: cyber ? "#000000" : glossy ? "#17243d" : glass ? "#26124a" : "#0f172a"

    readonly property color cardTop: cyber ? "#07090c" : glossy ? "#34456a" : glass ? Qt.rgba(1, 1, 1, 0.13) : "#1e293b"
    readonly property color cardBot: cyber ? "#07090c" : glossy ? "#172238" : glass ? Qt.rgba(1, 1, 1, 0.04) : "#1e293b"
    readonly property color cardBorder: cyber ? "#1b3a44" : glossy ? "#5d739c" : glass ? Qt.rgba(1, 1, 1, 0.28) : "#2b3a52"
    readonly property real shineAlpha: glossy ? 0.17 : glass ? 0.10 : 0.0
    readonly property real radius: cyber ? units.gu(0.7) : flat ? units.gu(1.2) : units.gu(1.6)

    readonly property color accent: cyber ? "#00e5ff" : glass ? "#a78bfa" : "#38bdf8"
    readonly property color accent2: cyber ? "#ffb300" : glass ? "#f0abfc" : "#7dd3fc"
    readonly property color text: cyber ? "#d6f3f7" : "#e8eef9"
    readonly property color sub: cyber ? "#5f8791" : "#9fb0cc"
    readonly property color ok: cyber ? "#39ff88" : "#4ade80"
    readonly property color warn: cyber ? "#ffb300" : "#fbbf24"
    readonly property color bad: cyber ? "#ff4d6d" : "#f87171"
    readonly property color track: cyber ? "#0e1a1f" : glossy ? "#0c1424" : glass ? Qt.rgba(0, 0, 0, 0.35) : "#334155"
    readonly property color bar: cyber ? "#000000" : glossy ? "#111b2e" : glass ? "#120a28" : "#111c33"

    // button base colours per tone
    function toneColor(tone) {
        if (cyber) return tone === "danger" ? "#ff4d6d" : tone === "neutral" ? "#5f8791" : "#00e5ff"
        if (tone === "danger") return "#c2413b"
        if (tone === "neutral") return glass ? "#6d5fa8" : "#5b6f93"
        return glass ? "#8b5cf6" : "#1d8fd6"
    }
    readonly property int fast: 160
    readonly property int smooth: 650
}
