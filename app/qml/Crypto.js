.pragma library
// SHA-256, HMAC-SHA256 and ChaCha20 (RFC 8439), matching agent/secure.go. Bytes are plain arrays.

var K = [
 0x428a2f98,0x71374491,0xb5c0fbcf,0xe9b5dba5,0x3956c25b,0x59f111f1,0x923f82a4,0xab1c5ed5,0xd807aa98,0x12835b01,0x243185be,0x550c7dc3,0x72be5d74,0x80deb1fe,0x9bdc06a7,0xc19bf174,
 0xe49b69c1,0xefbe4786,0x0fc19dc6,0x240ca1cc,0x2de92c6f,0x4a7484aa,0x5cb0a9dc,0x76f988da,0x983e5152,0xa831c66d,0xb00327c8,0xbf597fc7,0xc6e00bf3,0xd5a79147,0x06ca6351,0x14292967,
 0x27b70a85,0x2e1b2138,0x4d2c6dfc,0x53380d13,0x650a7354,0x766a0abb,0x81c2c92e,0x92722c85,0xa2bfe8a1,0xa81a664b,0xc24b8b70,0xc76c51a3,0xd192e819,0xd6990624,0xf40e3585,0x106aa070,
 0x19a4c116,0x1e376c08,0x2748774c,0x34b0bcb5,0x391c0cb3,0x4ed8aa4a,0x5b9cca4f,0x682e6ff3,0x748f82ee,0x78a5636f,0x84c87814,0x8cc70208,0x90befffa,0xa4506ceb,0xbef9a3f7,0xc67178f2]

function sha256(data) {
    var h = [0x6a09e667,0xbb67ae85,0x3c6ef372,0xa54ff53a,0x510e527f,0x9b05688c,0x1f83d9ab,0x5be0cd19]
    var m = data.slice(), bits = data.length * 8, i, j
    m.push(0x80)
    while (m.length % 64 !== 56) m.push(0)
    var hi = Math.floor(bits / 4294967296)
    m.push((hi >>> 24) & 255, (hi >>> 16) & 255, (hi >>> 8) & 255, hi & 255,
           (bits >>> 24) & 255, (bits >>> 16) & 255, (bits >>> 8) & 255, bits & 255)
    var w = new Array(64)
    function r(x, n) { return (x >>> n) | (x << (32 - n)) }
    for (i = 0; i < m.length; i += 64) {
        for (j = 0; j < 16; j++) w[j] = (m[i+4*j] << 24) | (m[i+4*j+1] << 16) | (m[i+4*j+2] << 8) | m[i+4*j+3]
        for (j = 16; j < 64; j++) {
            var s0 = r(w[j-15], 7) ^ r(w[j-15], 18) ^ (w[j-15] >>> 3)
            var s1 = r(w[j-2], 17) ^ r(w[j-2], 19) ^ (w[j-2] >>> 10)
            w[j] = (w[j-16] + s0 + w[j-7] + s1) | 0
        }
        var a = h[0], b = h[1], c = h[2], d = h[3], e = h[4], f = h[5], g = h[6], k = h[7]
        for (j = 0; j < 64; j++) {
            var t1 = (k + (r(e, 6) ^ r(e, 11) ^ r(e, 25)) + ((e & f) ^ (~e & g)) + K[j] + w[j]) | 0
            var t2 = ((r(a, 2) ^ r(a, 13) ^ r(a, 22)) + ((a & b) ^ (a & c) ^ (b & c))) | 0
            k = g; g = f; f = e; e = (d + t1) | 0; d = c; c = b; b = a; a = (t1 + t2) | 0
        }
        h = [(h[0]+a)|0, (h[1]+b)|0, (h[2]+c)|0, (h[3]+d)|0, (h[4]+e)|0, (h[5]+f)|0, (h[6]+g)|0, (h[7]+k)|0]
    }
    var out = []
    for (i = 0; i < 8; i++) out.push((h[i] >>> 24) & 255, (h[i] >>> 16) & 255, (h[i] >>> 8) & 255, h[i] & 255)
    return out
}

function hmac(key, data) {
    if (key.length > 64) key = sha256(key)
    var a = [], b = []
    for (var i = 0; i < 64; i++) { var v = i < key.length ? key[i] : 0; a.push(v ^ 0x36); b.push(v ^ 0x5c) }
    return sha256(b.concat(sha256(a.concat(data))))
}

function chacha20(key, nonce, data) {
    function word(a, i) { return (a[i] | (a[i+1] << 8) | (a[i+2] << 16) | (a[i+3] << 24)) | 0 }
    var st = [0x61707865, 0x3320646e, 0x79622d32, 0x6b206574], i
    for (i = 0; i < 8; i++) st.push(word(key, 4*i))
    st.push(0, word(nonce, 0), word(nonce, 4), word(nonce, 8))
    var out = new Array(data.length), x
    function q(a, b, c, d) {
        x[a] = (x[a] + x[b]) | 0; x[d] ^= x[a]; x[d] = (x[d] << 16) | (x[d] >>> 16)
        x[c] = (x[c] + x[d]) | 0; x[b] ^= x[c]; x[b] = (x[b] << 12) | (x[b] >>> 20)
        x[a] = (x[a] + x[b]) | 0; x[d] ^= x[a]; x[d] = (x[d] << 8) | (x[d] >>> 24)
        x[c] = (x[c] + x[d]) | 0; x[b] ^= x[c]; x[b] = (x[b] << 7) | (x[b] >>> 25)
    }
    for (var off = 0, n = 0; off < data.length; off += 64, n++) {
        st[12] = n
        x = st.slice()
        for (i = 0; i < 10; i++) {
            q(0,4,8,12); q(1,5,9,13); q(2,6,10,14); q(3,7,11,15)
            q(0,5,10,15); q(1,6,11,12); q(2,7,8,13); q(3,4,9,14)
        }
        for (i = 0; i < 64 && off + i < data.length; i++)
            out[off+i] = data[off+i] ^ ((((x[i >> 2] + st[i >> 2]) | 0) >>> (8 * (i & 3))) & 255)
    }
    return out
}

function utf8(s) {
    var e = unescape(encodeURIComponent(s)), a = []
    for (var i = 0; i < e.length; i++) a.push(e.charCodeAt(i))
    return a
}
function fromUtf8(a) {
    var s = ""
    for (var i = 0; i < a.length; i += 4096) s += String.fromCharCode.apply(null, a.slice(i, i + 4096))
    return decodeURIComponent(escape(s))
}
function hex(a) { var s = ""; for (var i = 0; i < a.length; i++) s += (a[i] < 16 ? "0" : "") + a[i].toString(16); return s }
function unhex(s) { var a = []; for (var i = 0; i + 1 < s.length; i += 2) a.push(parseInt(s.substr(i, 2), 16)); return a }

var B = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
function b64(a) {
    var s = ""
    for (var i = 0; i < a.length; i += 3) {
        var n = (a[i] << 16) | ((a[i+1] || 0) << 8) | (a[i+2] || 0)
        s += B[(n >> 18) & 63] + B[(n >> 12) & 63] + (i + 1 < a.length ? B[(n >> 6) & 63] : "=") + (i + 2 < a.length ? B[n & 63] : "=")
    }
    return s
}
function unb64(s) {
    var a = [], n = 0, bits = 0
    for (var i = 0; i < s.length; i++) {
        var v = B.indexOf(s[i])
        if (v < 0) continue
        n = ((n << 6) | v) & 0xffffff; bits += 6
        if (bits >= 8) { bits -= 8; a.push((n >> bits) & 255) }
    }
    return a
}

// ---- the channel ----
var counter = 0
function channel(keyHex) {
    var k = unhex(keyHex)
    return { enc: hmac(k, utf8("enc")), mac: hmac(k, utf8("mac")) }
}
function seal(ch, obj, t) {
    // the nonce only has to be unique; hashing mixes the time, a counter and Math.random
    var n = hex(hmac(ch.enc, utf8("nonce|" + Date.now() + "|" + (++counter) + "|" + Math.random() + "|" + Math.random())).slice(0, 12))
    var d = b64(chacha20(ch.enc, unhex(n), utf8(JSON.stringify(obj))))
    return { n: n, t: t, d: d, m: hex(hmac(ch.mac, utf8("req|" + n + "|" + t + "|" + d))) }
}
// returns the object, or null if the reply was not made by the holder of the key for this request
function open(ch, res, reqNonce) {
    if (!res || hex(hmac(ch.mac, utf8("res|" + reqNonce + "|" + res.n + "|" + res.d))) !== res.m) return null
    try { return JSON.parse(fromUtf8(chacha20(ch.enc, unhex(res.n), unb64(res.d)))) } catch (e) { return null }
}
