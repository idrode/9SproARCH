// Speaker + up to 3 waves that grow outwards, drawn by hand: copied from
// the laptop's island (~/.config/quickshell/modules/VolumeIcon.qml, the
// volume pill under the calendar button), user request. Each wave fills
// up completely before the next one is born: 0-33 % the first, 33-66 % the
// second, 66-100 % the third; it opens and gets more opaque as it fills.
// Give it a smoothed level (Behavior on level, 220 ms OutCubic, like the
// laptop's animLevel) and the waves grow / shrink with the volume.
// Only change from the laptop: default colours (no M3 palette here).
import QtQuick

Canvas {
    id: canvas

    property real  level:   0          // 0-100
    property bool  muted:   false
    property bool thin: false           // in thin line: the "negro" theme
    property color iconColor: "#000000"
    property color muteColor: "#000000"

    // true: muted tints the whole icon; false: only the slash is muteColor
    property bool tintOnMute: true

    implicitWidth:  22
    implicitHeight: 14

    onLevelChanged:      requestPaint()
    onMutedChanged:      requestPaint()
    onIconColorChanged:  requestPaint()
    onMuteColorChanged:  requestPaint()
    onThinChanged:       requestPaint()

    onPaint: {
        const ctx = getContext("2d")
        ctx.reset()

        const color = (muted && tintOnMute) ? muteColor : iconColor
        ctx.strokeStyle = color
        ctx.fillStyle   = color
        ctx.lineCap     = "round"
        ctx.lineJoin    = "round"

        const h  = height
        const cy = h / 2
        // the speaker, in the left third
        const boxW  = 3.5              // the box
        const coneW = 4.5              // the cone
        const x0    = 1.5
        const boxH  = h * 0.34
        const coneH = h * 0.78

        ctx.beginPath()
        ctx.moveTo(x0, cy - boxH / 2)
        ctx.lineTo(x0 + boxW, cy - boxH / 2)
        ctx.lineTo(x0 + boxW + coneW, cy - coneH / 2)
        ctx.lineTo(x0 + boxW + coneW, cy + coneH / 2)
        ctx.lineTo(x0 + boxW, cy + boxH / 2)
        ctx.lineTo(x0, cy + boxH / 2)
        ctx.closePath()
        ctx.lineWidth = 1.1
        if (thin) ctx.stroke()
        else ctx.fill()

        // waves: wave i fills while the volume goes through its third
        const waveX = x0 + boxW + coneW + 1
        for (let i = 0; i < 3; i++) {
            const f = Math.max(0, Math.min(1, (level - i * (100 / 3)) / (100 / 3)))
            if (f <= 0) continue

            const r = 2.5 + i * 3.2
            const span = (Math.PI / 3.4) * f
            ctx.globalAlpha = muted ? 1 : 0.35 + 0.65 * f
            ctx.lineWidth   = thin ? 1.1 : 1.5
            ctx.beginPath()
            ctx.arc(waveX, cy, r, -span, span)
            ctx.stroke()
        }
        ctx.globalAlpha = 1

        // muted: a slash across the icon
        if (muted) {
            ctx.strokeStyle = canvas.muteColor
            ctx.lineWidth   = thin ? 1.2 : 1.6
            ctx.beginPath()
            ctx.moveTo(width - 1.5, 1.5)
            ctx.lineTo(1.5, h - 1.5)
            ctx.stroke()
        }
    }
}
