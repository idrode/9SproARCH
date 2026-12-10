.pragma library
// A small QR code encoder (byte mode, error correction M, versions 1-15),
// after Project Nayuki's reference design. For the Wi-Fi share code.
//   encode(text) -> { size, modules: [[bool]] } (true = dark), or null
//   wifiString(ssid, security, psk) -> the "WIFI:..." text phones read

// error correction codewords per block and number of blocks, level M
var ECC_PER_BLOCK = [0, 10, 16, 26, 18, 24, 16, 18, 22, 22, 26, 30, 22, 22, 24, 24]
var NUM_BLOCKS    = [0,  1,  1,  1,  2,  2,  4,  4,  4,  5,  5,  5,  8,  9,  9, 10]

function rawModules(ver) {
    var r = (16 * ver + 128) * ver + 64
    if (ver >= 2) {
        var n = Math.floor(ver / 7) + 2
        r -= (25 * n - 10) * n - 55
        if (ver >= 7) r -= 36
    }
    return r
}
function dataCodewords(ver) {
    return Math.floor(rawModules(ver) / 8) - ECC_PER_BLOCK[ver] * NUM_BLOCKS[ver]
}

function utf8(s) {
    var out = []
    for (var i = 0; i < s.length; i++) {
        var c = s.charCodeAt(i)
        if (c >= 0xD800 && c < 0xDC00 && i + 1 < s.length)      // surrogate pair
            c = 0x10000 + ((c - 0xD800) << 10) + (s.charCodeAt(++i) - 0xDC00)
        if (c < 0x80) out.push(c)
        else if (c < 0x800) out.push(0xC0 | c >> 6, 0x80 | c & 63)
        else if (c < 0x10000) out.push(0xE0 | c >> 12, 0x80 | c >> 6 & 63, 0x80 | c & 63)
        else out.push(0xF0 | c >> 18, 0x80 | c >> 12 & 63, 0x80 | c >> 6 & 63, 0x80 | c & 63)
    }
    return out
}

// ── Reed-Solomon over GF(256), polynomial 0x11D ─────────────────────────
function gfMul(x, y) {
    var z = 0
    for (var i = 7; i >= 0; i--) {
        z = (z << 1) ^ ((z >>> 7) * 0x11D)
        z ^= ((y >>> i) & 1) * x
    }
    return z
}
function rsDivisor(degree) {
    var r = []
    for (var i = 0; i < degree - 1; i++) r.push(0)
    r.push(1)
    var root = 1
    for (i = 0; i < degree; i++) {
        for (var j = 0; j < r.length; j++) {
            r[j] = gfMul(r[j], root)
            if (j + 1 < r.length) r[j] ^= r[j + 1]
        }
        root = gfMul(root, 0x02)
    }
    return r
}
function rsRemainder(data, div) {
    var r = div.map(function () { return 0 })
    for (var k = 0; k < data.length; k++) {
        var f = data[k] ^ r.shift()
        r.push(0)
        for (var i = 0; i < div.length; i++) r[i] ^= gfMul(div[i], f)
    }
    return r
}

function alignPositions(ver) {
    if (ver === 1) return []
    var n = Math.floor(ver / 7) + 2
    var step = (ver === 32) ? 26 : Math.ceil((ver * 4 + 4) / (n * 2 - 2)) * 2
    var r = [6]
    for (var p = ver * 4 + 10; r.length < n; p -= step) r.splice(1, 0, p)
    return r
}

function encode(text, forceMask) {
    var bytes = utf8(text)
    var ver
    for (ver = 1; ver <= 15; ver++) {
        var ccBits = ver <= 9 ? 8 : 16
        if (4 + ccBits + bytes.length * 8 <= dataCodewords(ver) * 8) break
    }
    if (ver > 15) return null
    var cap = dataCodewords(ver) * 8

    // ── data bits ───────────────────────────────────────────────────────
    var bits = []
    function put(v, n) { for (var i = n - 1; i >= 0; i--) bits.push((v >>> i) & 1) }
    put(4, 4)                                   // byte mode
    put(bytes.length, ver <= 9 ? 8 : 16)
    for (var i = 0; i < bytes.length; i++) put(bytes[i], 8)
    put(0, Math.min(4, cap - bits.length))      // terminator
    put(0, (8 - bits.length % 8) % 8)
    for (var pad = 0xEC; bits.length < cap; pad ^= 0xEC ^ 0x11) put(pad, 8)
    var data = []
    for (i = 0; i < bits.length; i += 8) {
        var b = 0
        for (var j = 0; j < 8; j++) b = (b << 1) | bits[i + j]
        data.push(b)
    }

    // ── blocks + error correction, interleaved ──────────────────────────
    var nb = NUM_BLOCKS[ver], eccLen = ECC_PER_BLOCK[ver]
    var raw = Math.floor(rawModules(ver) / 8)
    var nShort = nb - raw % nb
    var shortLen = Math.floor(raw / nb)
    var div = rsDivisor(eccLen)
    var blocks = []
    var k = 0
    for (i = 0; i < nb; i++) {
        var dl = shortLen - eccLen + (i < nShort ? 0 : 1)
        var dat = data.slice(k, k + dl)
        k += dl
        var ecc = rsRemainder(dat, div)
        if (i < nShort) dat.push(0)             // placeholder, skipped below
        blocks.push(dat.concat(ecc))
    }
    var all = []
    for (i = 0; i < blocks[0].length; i++)
        for (j = 0; j < blocks.length; j++)
            if (i !== shortLen - eccLen || j >= nShort) all.push(blocks[j][i])

    // ── the matrix ──────────────────────────────────────────────────────
    var size = ver * 4 + 17
    var m = [], fn = []
    for (i = 0; i < size; i++) {
        m.push([]); fn.push([])
        for (j = 0; j < size; j++) { m[i].push(false); fn[i].push(false) }
    }
    function set(x, y, d) { m[y][x] = d; fn[y][x] = true }

    for (i = 0; i < size; i++) { set(6, i, i % 2 === 0); set(i, 6, i % 2 === 0) }
    function finder(cx, cy) {
        for (var dy = -4; dy <= 4; dy++)
            for (var dx = -4; dx <= 4; dx++) {
                var d = Math.max(Math.abs(dx), Math.abs(dy)), x = cx + dx, y = cy + dy
                if (x >= 0 && x < size && y >= 0 && y < size) set(x, y, d !== 2 && d !== 4)
            }
    }
    finder(3, 3); finder(size - 4, 3); finder(3, size - 4)
    var al = alignPositions(ver)
    for (i = 0; i < al.length; i++)
        for (j = 0; j < al.length; j++) {
            if ((i === 0 && j === 0) || (i === 0 && j === al.length - 1) || (i === al.length - 1 && j === 0))
                continue
            for (var dy = -2; dy <= 2; dy++)
                for (var dx = -2; dx <= 2; dx++)
                    set(al[i] + dx, al[j] + dy, Math.max(Math.abs(dx), Math.abs(dy)) !== 1)
        }
    function drawFormat(mask) {
        var d = (0 << 3) | mask                  // level M = 00
        var rem = d
        for (var t = 0; t < 10; t++) rem = (rem << 1) ^ ((rem >>> 9) * 0x537)
        var f = ((d << 10) | rem) ^ 0x5412
        function bit(n) { return ((f >>> n) & 1) !== 0 }
        for (t = 0; t <= 5; t++) set(8, t, bit(t))
        set(8, 7, bit(6)); set(8, 8, bit(7)); set(7, 8, bit(8))
        for (t = 9; t < 15; t++) set(14 - t, 8, bit(t))
        for (t = 0; t < 8; t++) set(size - 1 - t, 8, bit(t))
        for (t = 8; t < 15; t++) set(8, size - 15 + t, bit(t))
        set(8, size - 8, true)
    }
    drawFormat(0)                                // reserve the area
    if (ver >= 7) {
        var rem = ver
        for (i = 0; i < 12; i++) rem = (rem << 1) ^ ((rem >>> 11) * 0x1F25)
        var vb = (ver << 12) | rem
        for (i = 0; i < 18; i++) {
            var bt = ((vb >>> i) & 1) !== 0
            var a = size - 11 + i % 3, c = Math.floor(i / 3)
            set(a, c, bt); set(c, a, bt)
        }
    }

    // data, in the zigzag
    var bi = 0
    for (var right = size - 1; right >= 1; right -= 2) {
        if (right === 6) right = 5
        for (var vert = 0; vert < size; vert++)
            for (j = 0; j < 2; j++) {
                var x = right - j
                var up = ((right + 1) & 2) === 0
                var y = up ? size - 1 - vert : vert
                if (!fn[y][x] && bi < all.length * 8) {
                    m[y][x] = ((all[bi >>> 3] >>> (7 - (bi & 7))) & 1) !== 0
                    bi++
                }
            }
    }

    function applyMask(mask) {
        for (var y = 0; y < size; y++)
            for (var x = 0; x < size; x++) {
                if (fn[y][x]) continue
                var inv
                switch (mask) {
                case 0: inv = (x + y) % 2 === 0; break
                case 1: inv = y % 2 === 0; break
                case 2: inv = x % 3 === 0; break
                case 3: inv = (x + y) % 3 === 0; break
                case 4: inv = (Math.floor(x / 3) + Math.floor(y / 2)) % 2 === 0; break
                case 5: inv = x * y % 2 + x * y % 3 === 0; break
                case 6: inv = (x * y % 2 + x * y % 3) % 2 === 0; break
                default: inv = ((x + y) % 2 + x * y % 3) % 2 === 0
                }
                if (inv) m[y][x] = !m[y][x]
            }
    }
    function penalty() {
        var p = 0, x, y, run, prev, dark = 0
        function lines(get) {
            for (var a = 0; a < size; a++) {
                run = 0; prev = null
                for (var b = 0; b < size; b++) {
                    var v = get(a, b)
                    if (v === prev) { run++; if (run === 5) p += 3; else if (run > 5) p++ }
                    else { prev = v; run = 1 }
                }
                // finder-like patterns, with 4 light modules on one side
                for (b = 0; b + 7 <= size; b++) {
                    if (get(a, b) && !get(a, b + 1) && get(a, b + 2) && get(a, b + 3) && get(a, b + 4)
                        && !get(a, b + 5) && get(a, b + 6)) {
                        var before = true, after = true
                        for (var t = 1; t <= 4; t++) {
                            if (b - t >= 0 && get(a, b - t)) before = false
                            if (b + 6 + t < size && get(a, b + 6 + t)) after = false
                        }
                        if (before || after) p += 40
                    }
                }
            }
        }
        lines(function (a, b) { return m[a][b] })
        lines(function (a, b) { return m[b][a] })
        for (y = 0; y < size - 1; y++)
            for (x = 0; x < size - 1; x++) {
                var c = m[y][x]
                if (c === m[y][x + 1] && c === m[y + 1][x] && c === m[y + 1][x + 1]) p += 3
            }
        for (y = 0; y < size; y++) for (x = 0; x < size; x++) if (m[y][x]) dark++
        var total = size * size
        var kk = Math.ceil(Math.abs(dark * 20 - total * 10) / total) - 1
        p += Math.max(0, kk) * 10
        return p
    }
    var best = 0, bestP = Infinity
    if (forceMask !== undefined) { applyMask(forceMask); drawFormat(forceMask); return { size: size, modules: m, mask: forceMask, version: ver } }
    for (var mask = 0; mask < 8; mask++) {
        applyMask(mask); drawFormat(mask)
        var pp = penalty()
        if (pp < bestP) { bestP = pp; best = mask }
        applyMask(mask)                          // undo (xor)
    }
    applyMask(best); drawFormat(best)
    return { size: size, modules: m, mask: best }
}

function esc(s) { return s.replace(/([\\;,:"])/g, "\\$1") }
function wifiString(ssid, security, psk) {
    var t = security === "open" ? "nopass" : security === "wep" ? "WEP" : "WPA"
    return "WIFI:T:" + t + ";S:" + esc(ssid) + ";" + (t === "nopass" ? "" : "P:" + esc(psk || "") + ";") + ";"
}
