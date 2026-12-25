import QtQuick 2.12
import "."

// History graph that glides left as each new sample arrives (no jump).
// `values` is an array updated in place; `tick` changes whenever a sample was appended.
// The curve is painted ONCE per sample; the glide is a plain slide of the finished canvas, which the GPU
// does for free. (Repainting a canvas on every animation frame used to keep the phone's CPU/GPU busy.)
Item {
    id: c
    property var values: []
    property int tick: 0
    property real maxValue: 100      // 0 = auto-scale
    property color lineColor: Skin.accent
    property int glide: 0            // ms; 0 = no animation (cheapest)
    clip: true
    readonly property real step: width / 89
    property bool slidePending: false

    onTickChanged: { slidePending = true; cv.requestPaint() }
    onWidthChanged: cv.requestPaint()
    onLineColorChanged: cv.requestPaint()

    Canvas {
        id: cv
        width: c.width + c.step
        height: c.height
        x: 0
        // paint on the GPU instead of rasterising the curve on the CPU every sample
        renderTarget: Canvas.FramebufferObject
        renderStrategy: Canvas.Cooperative
        NumberAnimation { id: slide; target: cv; property: "x"; from: 0; to: -c.step; duration: c.glide; easing.type: Easing.OutCubic }
        // glide 0: no slide animation, the canvas just sits one step left (newest point at the right edge)
        onPainted: if (c.slidePending) { c.slidePending = false; if (c.glide > 0) slide.restart(); else cv.x = -c.step }

        onPaint: {
            var ctx = getContext("2d")
            ctx.reset()
            var v = c.values || []
            if (v.length < 2) return
            var mx = c.maxValue
            if (mx <= 0) { mx = 1; for (var k = 0; k < v.length; k++) if (v[k] > mx) mx = v[k] }
            var w = width, h = height, step = c.step
            // newest point at the right end; sliding the canvas left by one step brings it onto the screen
            var pts = []
            for (var i = 0; i < v.length; i++) pts.push([w - (v.length - 1 - i) * step, h - 2 - Math.min(v[i] / mx, 1) * (h - 6)])
            // smooth curve through the points
            ctx.beginPath()
            ctx.moveTo(pts[0][0], pts[0][1])
            for (var j = 1; j < pts.length; j++) {
                var mxp = (pts[j - 1][0] + pts[j][0]) / 2
                ctx.bezierCurveTo(mxp, pts[j - 1][1], mxp, pts[j][1], pts[j][0], pts[j][1])
            }
            ctx.lineWidth = 2.2
            ctx.lineJoin = "round"
            ctx.strokeStyle = c.lineColor
            ctx.stroke()
            ctx.lineTo(pts[pts.length - 1][0], h)
            ctx.lineTo(pts[0][0], h)
            ctx.closePath()
            var g = ctx.createLinearGradient(0, 0, 0, h)
            g.addColorStop(0, Qt.rgba(c.lineColor.r, c.lineColor.g, c.lineColor.b, 0.38))
            g.addColorStop(1, Qt.rgba(c.lineColor.r, c.lineColor.g, c.lineColor.b, 0.02))
            ctx.fillStyle = g
            ctx.fill()
        }
    }
}
