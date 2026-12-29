// The Wi-Fi button's icon (QuickPanel.qml): icons/wifi-bold-N.svg drawn by
// hand (same dot and two arcs, 16 x 16 box) so it can move:
//   · powered off: the same icon with a slash drawn across it
//   · powered on: the slash goes away and the bands fill one after another,
//     each opening from its middle and getting more opaque, like the waves
//     of VolumeIcon.qml; it stays full until the network is known (8 s at
//     most) and then settles on the real signal
import QtQuick
import "slash.js" as Slash

Canvas {
    id: canvas

    property bool  powered: true
    property int   bars: 0               // real signal: 0 (no network) .. 3
    property bool thin: false            // in thin line: the "negro" theme's buttons
    property color color: "#000000"

    // no bindings here: they would jump to the end before the animations run
    property real level: 0               // bands filled, 0 .. 3
    property real slash: 0               // how much of the slash is drawn
    property bool ready: false
    Component.onCompleted: { level = powered ? bars : 3; slash = powered ? 0 : 1; ready = true }

    implicitWidth:  30
    implicitHeight: 30

    onLevelChanged: requestPaint()
    onSlashChanged: requestPaint()
    onColorChanged: requestPaint()
    onThinChanged: requestPaint()

    onPoweredChanged: {
        if (!ready) return
        fillAnim.stop(); settleAnim.stop(); waitNet.stop()
        slashAnim.to = powered ? 0 : 1
        slashAnim.restart()
        if (powered) { level = 0; fillAnim.restart() }
        else settle(3)
    }
    onBarsChanged: if (ready && powered && !fillAnim.running) settleReal()

    function settle(v) { settleAnim.to = v; settleAnim.restart() }
    function settleReal() {
        if (bars === 0 && waitNet.running) return   // still connecting
        waitNet.stop()
        settle(bars)
    }

    NumberAnimation { id: slashAnim; target: canvas; property: "slash"
                      duration: 220; easing.type: Easing.OutCubic }
    NumberAnimation { id: settleAnim; target: canvas; property: "level"
                      duration: 220; easing.type: Easing.OutCubic }
    SequentialAnimation {
        id: fillAnim
        PauseAnimation { duration: 120 }
        NumberAnimation { target: canvas; property: "level"; from: 0; to: 3
                          duration: 750; easing.type: Easing.InOutSine }
        onFinished: { waitNet.restart(); canvas.settleReal() }
    }
    Timer { id: waitNet; interval: 8000; onTriggered: canvas.settle(canvas.bars) }

    onPaint: {
        const ctx = getContext("2d")
        ctx.reset()
        ctx.scale(width / 16, height / 16)
        ctx.strokeStyle = canvas.color
        ctx.fillStyle   = canvas.color
        ctx.lineCap     = "round"

        const part = i => Math.max(0, Math.min(1, level - i))
        const dim = 0.3, up = -Math.PI / 2

        // the dot
        const d = part(0)
        ctx.globalAlpha = dim + (1 - dim) * d
        ctx.beginPath()
        ctx.arc(8, 12, thin ? 1.1 : 1.75, 0, 2 * Math.PI)
        ctx.fill()

        // the arcs (centre, radius and half angle of the SVG's paths)
        const arcs = [{ cy: 12, r: 4.6, a: 0.838 }, { cy: 12, r: 8.4, a: 0.838 }]
        ctx.lineWidth = thin ? 1.05 : 2.4
        for (let i = 0; i < 2; i++) {
            const g = arcs[i], f = part(i + 1)
            if (f < 1) {                 // the empty band below
                ctx.globalAlpha = dim
                ctx.beginPath()
                ctx.arc(8, g.cy, g.r, up - g.a, up + g.a)
                ctx.stroke()
            }
            if (f > 0) {
                ctx.globalAlpha = 0.35 + 0.65 * f
                ctx.beginPath()
                ctx.arc(8, g.cy, g.r, up - g.a * f, up + g.a * f)
                ctx.stroke()
            }
        }
        ctx.globalAlpha = 1

        Slash.draw(ctx, slash, true, thin ? 1.05 : 1.5)
    }
}
