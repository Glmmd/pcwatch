import QtQuick 2.12
import "."

// History graph that glides left as each new sample arrives (no jump).
// `values` is an array updated in place; `tick` changes whenever a sample was appended.
Canvas {
    id: c
    property var values: []
    property int tick: 0
    property real maxValue: 100      // 0 = auto-scale
    property color lineColor: Skin.accent
    property real phase: 1           // 0 -> 1 over each sample interval
    property int glide: 600

    onTickChanged: { glideAnim.restart() }
    onPhaseChanged: requestPaint()
    onWidthChanged: requestPaint()
    onLineColorChanged: requestPaint()
    NumberAnimation on phase { id: glideAnim; from: 0; to: 1; duration: c.glide; easing.type: Easing.OutCubic; running: false }

    onPaint: {
        var ctx = getContext("2d")
        ctx.reset()
        var v = values || []
        if (v.length < 2) return
        var mx = maxValue
        if (mx <= 0) { mx = 1; for (var k = 0; k < v.length; k++) if (v[k] > mx) mx = v[k] }
        var w = width, h = height, step = w / 89
        // newest point sits at the right edge; older points shift left by one step as `phase` goes 0 -> 1
        var x0 = w - (v.length - 1) * step + step * (1 - phase)
        var pts = []
        for (var i = 0; i < v.length; i++) pts.push([x0 + i * step, h - 2 - Math.min(v[i] / mx, 1) * (h - 6)])
        // smooth curve through the points
        ctx.beginPath()
        ctx.moveTo(pts[0][0], pts[0][1])
        for (var j = 1; j < pts.length; j++) {
            var mxp = (pts[j - 1][0] + pts[j][0]) / 2
            ctx.bezierCurveTo(mxp, pts[j - 1][1], mxp, pts[j][1], pts[j][0], pts[j][1])
        }
        ctx.lineWidth = 2.2
        ctx.lineJoin = "round"
        ctx.strokeStyle = lineColor
        ctx.stroke()
        ctx.lineTo(pts[pts.length - 1][0], h)
        ctx.lineTo(pts[0][0], h)
        ctx.closePath()
        var g = ctx.createLinearGradient(0, 0, 0, h)
        g.addColorStop(0, Qt.rgba(lineColor.r, lineColor.g, lineColor.b, 0.38))
        g.addColorStop(1, Qt.rgba(lineColor.r, lineColor.g, lineColor.b, 0.02))
        ctx.fillStyle = g
        ctx.fill()
    }
}
