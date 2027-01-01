// One sound sample, drawn solid as in an audio editor, that keeps turning into
// another while a song plays (Media.qml), for the bar (`vertical`) and the
// closed island. Made up: listening to the real sound would keep an audio
// stream and its sums running. To cost little it takes 12 small steps a second
// instead of being animated at 120 Hz, and each one waits for the frame of the
// one before: hidden or with the screen off there are no frames, so it stops by
// itself. Paused, it is a thin line.
import QtQuick
import QtQuick.Window

Canvas {
    id: root
    property bool vertical: false
    property real length: 26            // along the sample
    property real thick: 20             // its loudest point
    property color color: Theme.name === "negro" || Theme.side ? Theme.orange : Theme.fg
    property bool active: true          // false: covered by something, no need to move
    readonly property bool running: active && visible && Media.playing
    readonly property int points: Math.max(2, Math.round(length / 1.5))
    property var now: []                // each point's two sides, 0..1: [a, b, a, b...]
    property var goal: []
    property int steps: 0
    width: vertical ? thick : length
    height: vertical ? length : thick

    // another sample: one to three hits that die away, with their grain
    function shape() {
        const hits = []
        for (let i = 0, n = 1 + Math.floor(Math.random() * 3); i < n; i++)
            hits.push({ at: 0.08 + 0.75 * Math.random(), loud: i ? 0.35 + 0.5 * Math.random() : 1, tail: 0.12 + 0.3 * Math.random() })
        const s = []
        for (let i = 0; i < points; i++) {
            const t = i / (points - 1)
            let e = 0.08
            for (const h of hits) e = Math.max(e, h.loud * (t < h.at ? Math.exp((t - h.at) / 0.05) : Math.exp((h.at - t) / h.tail)))
            e *= Math.min(1, t * 12, (1 - t) * 8)       // silent at both ends
            s.push(e * (0.4 + 0.6 * Math.random()), e * (0.4 + 0.6 * Math.random()))
        }
        return s
    }
    function step() {
        if (steps++ % 9 === 0 || goal.length !== points * 2) goal = shape()
        now = goal.map((g, i) => { const v = now[i] || 0; return v + (g - v) * 0.3 })
        requestPaint()
    }
    onRunningChanged: if (running) step(); else { tick.stop(); now = []; requestPaint() }
    Component.onCompleted: if (running) step()
    onColorChanged: requestPaint()
    Timer { id: tick; interval: 80; onTriggered: root.step() }
    Connections {
        target: root.running ? root.Window.window : null
        function onFrameSwapped() { if (!tick.running) tick.start() }
    }

    onPaint: {
        const c = getContext("2d")
        c.reset()
        if (vertical) c.transform(0, 1, 1, 0, 0, 0)     // along y
        const mid = thick / 2, gap = length / (points - 1)
        const side = (i, k) => 0.6 + (mid - 0.6) * (now[i * 2 + k] || 0)
        c.fillStyle = color
        c.beginPath()
        c.moveTo(0, mid - side(0, 0))
        for (let i = 1; i < points; i++) c.lineTo(i * gap, mid - side(i, 0))
        for (let i = points - 1; i >= 0; i--) c.lineTo(i * gap, mid + side(i, 1))
        c.closePath()
        c.fill()
    }
}
