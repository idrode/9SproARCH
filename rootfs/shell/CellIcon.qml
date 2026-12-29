// Mobile signal in the style of WifiIcon.qml: four thick rounded bars in the
// same 16 x 16 box, the empty ones dim. They fill one after another, from
// the bottom up, when the signal changes; no radio: full bars with a slash.
import QtQuick
import "slash.js" as Slash

Canvas {
    id: canvas

    property bool  powered: true
    property int   bars: 0               // 0 (no signal) .. 4
    property bool thin: false            // in thin line: the "negro" theme's buttons
    property color color: "#000000"

    property real level: powered ? bars : 4
    property real slash: powered ? 0 : 1
    Behavior on level { NumberAnimation { duration: 400; easing.type: Easing.OutCubic } }
    Behavior on slash { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

    implicitWidth:  30
    implicitHeight: 30

    onLevelChanged: requestPaint()
    onSlashChanged: requestPaint()
    onColorChanged: requestPaint()
    onThinChanged: requestPaint()

    onPaint: {
        const ctx = getContext("2d")
        ctx.reset()
        ctx.scale(width / 16, height / 16)
        ctx.strokeStyle = canvas.color
        ctx.lineCap     = "round"
        ctx.lineWidth   = thin ? 1.2 : 2.6

        const dim = 0.3, base = 12.4
        const tops = [11.6, 9, 6.35, 3.7]
        for (let i = 0; i < 4; i++) {
            const x = 2.2 + i * 3.87
            const f = Math.max(0, Math.min(1, level - i))
            if (f < 1) {
                ctx.globalAlpha = dim
                ctx.beginPath()
                ctx.moveTo(x, base); ctx.lineTo(x, tops[i])
                ctx.stroke()
            }
            if (f > 0) {
                ctx.globalAlpha = 0.35 + 0.65 * f
                ctx.beginPath()
                ctx.moveTo(x, base); ctx.lineTo(x, base + (tops[i] - base) * f)
                ctx.stroke()
            }
        }
        ctx.globalAlpha = 1

        Slash.draw(ctx, slash, true, thin ? 1.05 : 1.5)
    }
}
