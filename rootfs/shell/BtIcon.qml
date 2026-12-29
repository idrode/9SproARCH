// The Bluetooth button's icon, in the style of WifiIcon.qml: the rune with a
// thick round stroke. Off: a slash drawn across it and the rune dims (the
// slash runs along one of its diagonals: a gap would erase it). Turned on: the slash
// goes away and the rune is traced in one stroke over its dim self.
import QtQuick
import "slash.js" as Slash

Canvas {
    id: canvas

    property bool  powered: true
    property bool thin: false            // in thin line: the "negro" theme's buttons
    property color color: "#000000"

    // no bindings here: they would jump to the end before the animations run
    property real trace: 1               // how much of the rune is drawn
    property real slash: 0
    property bool ready: false
    Component.onCompleted: { slash = powered ? 0 : 1; ready = true }

    implicitWidth:  30
    implicitHeight: 30

    onTraceChanged: requestPaint()
    onSlashChanged: requestPaint()
    onColorChanged: requestPaint()
    onThinChanged: requestPaint()

    onPoweredChanged: {
        if (!ready) return
        traceAnim.stop()
        slashAnim.to = powered ? 0 : 1
        slashAnim.restart()
        if (powered) { trace = 0; traceAnim.restart() }
        else trace = 1
    }
    NumberAnimation { id: slashAnim; target: canvas; property: "slash"
                      duration: 220; easing.type: Easing.OutCubic }
    SequentialAnimation {
        id: traceAnim
        PauseAnimation { duration: 120 }
        NumberAnimation { target: canvas; property: "trace"; from: 0; to: 1
                          duration: 650; easing.type: Easing.InOutSine }
    }

    readonly property var rune: [[4.4, 4.9], [11.6, 11.1], [8, 14.1], [8, 1.9], [11.6, 4.9], [4.4, 11.1]]

    // the rune up to p of its length
    function path(ctx, p) {
        let left = 0
        for (let i = 1; i < rune.length; i++)
            left += Math.hypot(rune[i][0] - rune[i-1][0], rune[i][1] - rune[i-1][1])
        left *= p
        ctx.beginPath()
        ctx.moveTo(rune[0][0], rune[0][1])
        for (let i = 1; i < rune.length && left > 0; i++) {
            const a = rune[i-1], b = rune[i]
            const len = Math.hypot(b[0] - a[0], b[1] - a[1])
            const f = Math.min(1, left / len)
            ctx.lineTo(a[0] + (b[0] - a[0]) * f, a[1] + (b[1] - a[1]) * f)
            left -= len
        }
    }

    onPaint: {
        const ctx = getContext("2d")
        ctx.reset()
        ctx.scale(width / 16, height / 16)
        ctx.strokeStyle = canvas.color
        ctx.lineCap     = "round"
        ctx.lineJoin    = "round"
        ctx.lineWidth   = thin ? 1.05 : 1.9

        if (trace < 1) {
            ctx.globalAlpha = 0.3
            path(ctx, 1)
            ctx.stroke()
        }
        if (trace > 0) {
            ctx.globalAlpha = 1 - 0.6 * slash
            path(ctx, trace)
            ctx.stroke()
        }
        Slash.draw(ctx, slash, false, thin ? 1.05 : 1.5)
    }
}
