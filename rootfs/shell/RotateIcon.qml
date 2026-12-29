// The rotation button's icon, in the style of WifiIcon.qml: a tilted phone
// between two arcs; rotation locked = dimmed with a slash (no gap: it
// would cut the phone in two, like a broken link). Unlocking it, the
// phone gives a half turn.
import QtQuick
import "slash.js" as Slash

Canvas {
    id: canvas

    property bool  powered: true         // false: rotation locked
    property bool thin: false            // in thin line: the "negro" theme's buttons
    property color color: "#000000"

    // no bindings here: they would jump to the end before the animations run
    property real turn: 0                // degrees
    property real slash: 0
    property bool ready: false
    Component.onCompleted: { slash = powered ? 0 : 1; ready = true }

    implicitWidth:  30
    implicitHeight: 30

    onTurnChanged:  requestPaint()
    onSlashChanged: requestPaint()
    onColorChanged: requestPaint()
    onThinChanged: requestPaint()

    onPoweredChanged: {
        if (!ready) return
        turnAnim.stop(); turn = 0
        slashAnim.to = powered ? 0 : 1
        slashAnim.restart()
        if (powered) turnAnim.restart()
    }
    NumberAnimation { id: slashAnim; target: canvas; property: "slash"
                      duration: 220; easing.type: Easing.OutCubic }
    SequentialAnimation {
        id: turnAnim
        PauseAnimation { duration: 120 }
        NumberAnimation { target: canvas; property: "turn"; from: 0; to: 180
                          duration: 650; easing.type: Easing.InOutCubic }
    }

    onPaint: {
        const ctx = getContext("2d")
        ctx.reset()
        ctx.scale(width / 16, height / 16)
        ctx.strokeStyle = canvas.color
        ctx.lineCap     = "round"
        ctx.lineWidth   = thin ? 1.05 : 1.9
        ctx.globalAlpha = 1 - 0.6 * slash

        ctx.save()
        ctx.translate(8, 8)
        ctx.rotate((45 + turn) * Math.PI / 180)
        ctx.beginPath()
        ctx.roundedRect(-2.7, -4.7, 5.4, 9.4, 1.6, 1.6)
        ctx.stroke()
        ctx.restore()

        // the arcs, in the two corners the phone leaves free
        const r = 6.5, a = 0.5
        for (const mid of [-3 * Math.PI / 4, Math.PI / 4]) {
            ctx.beginPath()
            ctx.arc(8, 8, r, mid - a, mid + a)
            ctx.stroke()
        }
        Slash.draw(ctx, slash, false, thin ? 1.05 : 1.5)
    }
}
