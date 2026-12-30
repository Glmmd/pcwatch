// Decodes camera frames off the UI thread: jsQR takes hundreds of ms per frame on a phone, and run
// in ScanPage itself it froze the preview.
Qt.include("jsQR.js")

WorkerScript.onMessage = function (m) {
    var n = m.n, d = new Uint8ClampedArray(n * n * 4), text = "", error = ""
    for (var i = 0, j = 0; i < n * n; i++, j += 4) { d[j] = d[j + 1] = d[j + 2] = m.grey[i]; d[j + 3] = 255 }
    try {
        var f = typeof module.exports === "function" ? module.exports : module.exports.default
        // our codes are dark on light: not trying the inverted picture too saves time
        var r = f(d, n, n, { inversionAttempts: "dontInvert" })
        if (r && r.data) text = r.data
    } catch (e) { error = "" + e }
    WorkerScript.sendMessage({ text: text, error: error })
}
