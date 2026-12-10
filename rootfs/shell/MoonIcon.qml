// Brightness as a moon in a ring, the same icon as the laptop's Touch Bar
// (barux, icon_style "circle", circle_fill "moon"): lit from the right, new
// at 0, first quarter at 50 %, full at 100 %, over a faint unlit disc. The lit
// AREA follows the level. Whoever sets `level` animates it.
import QtQuick

Canvas {
    id: m
    property real level: 0.5          // 0..1
    property color color: "#ffffff"
    property int size: 24

    implicitWidth: size
    implicitHeight: size
    onLevelChanged: requestPaint()
    onColorChanged: requestPaint()

    onPaint: {
        const c = getContext("2d")
        c.reset()
        // barux's proportions: 28 px across, ring 2.5, gap 2
        const k = Math.min(width, height) / 28, cx = width / 2, cy = height / 2
        const ring = 2.5 * k, r = (14 - 2.5 - 2) * k
        c.strokeStyle = m.color
        c.lineWidth = ring
        c.beginPath(); c.arc(cx, cy, 14 * k - ring / 2, 0, 2 * Math.PI); c.stroke()
        c.fillStyle = m.color
        c.globalAlpha = 0.15
        c.beginPath(); c.arc(cx, cy, r, 0, 2 * Math.PI); c.fill()
        c.globalAlpha = 1
        const lit = Math.max(0, Math.min(1, m.level))
        if (lit <= 0) return
        // right half circle down, then the terminator back up: half an
        // ellipse, bulging right while a crescent, left once gibbous
        const rx = r * (1 - 2 * lit), n = 40
        c.beginPath()
        for (let i = 0; i <= n; i++) {
            const a = -Math.PI / 2 + Math.PI * i / n
            c.lineTo(cx + r * Math.cos(a), cy + r * Math.sin(a))
        }
        for (let i = n - 1; i > 0; i--) {
            const a = -Math.PI / 2 + Math.PI * i / n
            c.lineTo(cx + rx * Math.cos(a), cy + r * Math.sin(a))
        }
        c.closePath(); c.fill()
    }
}
