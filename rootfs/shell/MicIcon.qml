// The microphone button's icon, in the style of WifiIcon.qml: muted = a
// slash across it; unmuted = the capsule fills from the bottom up.
import QtQuick
import "slash.js" as Slash

Canvas {
    id: canvas

    property bool  powered: true         // false: muted
    property bool thin: false            // in thin line: the "negro" theme's buttons
    property color color: "#000000"

    // no bindings here: they would jump to the end before the animations run
    property real level: 1
    property real slash: 0
    property bool ready: false
    Component.onCompleted: { slash = powered ? 0 : 1; ready = true }

    implicitWidth:  30
    implicitHeight: 30

    onLevelChanged: requestPaint()
    onSlashChanged: requestPaint()
    onColorChanged: requestPaint()
    onThinChanged: requestPaint()

    onPoweredChanged: {
        if (!ready) return
        fillAnim.stop()
        slashAnim.to = powered ? 0 : 1
        slashAnim.restart()
        if (powered) { level = 0; fillAnim.restart() }
        else level = 1
    }
    NumberAnimation { id: slashAnim; target: canvas; property: "slash"
                      duration: 220; easing.type: Easing.OutCubic }
    SequentialAnimation {
        id: fillAnim
        PauseAnimation { duration: 120 }
        NumberAnimation { target: canvas; property: "level"; from: 0; to: 1
                          duration: 500; easing.type: Easing.InOutSine }
    }

    onPaint: {
        const ctx = getContext("2d")
        ctx.reset()
        ctx.scale(width / 16, height / 16)
        ctx.strokeStyle = canvas.color
        ctx.lineCap     = "round"

        // the capsule: a thick round line, dim, and the filled part over it
        // thin: its outline, and what filled it goes away at the end
        const bottom = 6.9, top = 4
        if (thin) {
            ctx.lineWidth = 1.05
            ctx.beginPath(); ctx.roundedRect(5.9, 1.9, 4.2, 7.4, 2.1, 2.1); ctx.stroke()
        }
        ctx.lineWidth = thin ? 4.2 : 4.8
        if (level < 1 && !thin) {
            ctx.globalAlpha = 0.3
            ctx.beginPath(); ctx.moveTo(8, bottom); ctx.lineTo(8, top); ctx.stroke()
        }
        if (level > 0 && !(thin && level === 1)) {
            ctx.save()
            ctx.globalAlpha = thin ? Math.min(1, (1 - level) / 0.35) : 1
            ctx.beginPath()
            ctx.rect(0, 9.3 - 7.7 * level, 16, 7.7 * level)
            ctx.clip()
            ctx.beginPath(); ctx.moveTo(8, bottom); ctx.lineTo(8, top); ctx.stroke()
            ctx.restore()
        }
        // the holder and the stem
        ctx.globalAlpha = 1
        ctx.lineWidth = thin ? 1.05 : 1.8
        ctx.beginPath()
        ctx.arc(8, 7, 4.8, 0.06, Math.PI - 0.06)
        ctx.stroke()
        ctx.beginPath(); ctx.moveTo(8, 12); ctx.lineTo(8, 14.1); ctx.stroke()

        Slash.draw(ctx, slash, true, thin ? 1.05 : 1.5)
    }
}
