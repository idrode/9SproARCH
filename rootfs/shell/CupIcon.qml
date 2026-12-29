// The "screen always on" button's icon, in the style of WifiIcon.qml: a cup
// of coffee; on = its steam rises, off = only the cup.
import QtQuick

Canvas {
    id: canvas

    property bool  powered: true         // false: the screen turns off as usual
    property bool thin: false            // in thin line: the "negro" theme's buttons
    property color color: "#000000"

    // no binding here: it would jump to the end before the animation runs
    property real steam: 0
    property bool ready: false
    Component.onCompleted: { steam = powered ? 1 : 0; ready = true }

    implicitWidth:  30
    implicitHeight: 30

    onSteamChanged: requestPaint()
    onColorChanged: requestPaint()
    onThinChanged: requestPaint()

    onPoweredChanged: {
        if (!ready) return
        steamAnim.to = powered ? 1 : 0
        steamAnim.restart()
    }
    NumberAnimation { id: steamAnim; target: canvas; property: "steam"
                      duration: 450; easing.type: Easing.InOutSine }

    onPaint: {
        const ctx = getContext("2d")
        ctx.reset()
        ctx.scale(width / 16, height / 16)
        ctx.strokeStyle = canvas.color
        ctx.fillStyle   = canvas.color
        ctx.lineCap     = "round"
        ctx.lineJoin    = "round"
        ctx.lineWidth   = thin ? 1.05 : 1.8

        // the cup, solid (thin: its outline), and its handle
        ctx.beginPath()
        ctx.moveTo(3, 7.4); ctx.lineTo(10.6, 7.4); ctx.lineTo(10.6, 10.6)
        ctx.quadraticCurveTo(10.6, 13.4, 7.8, 13.4)
        ctx.lineTo(5.8, 13.4)
        ctx.quadraticCurveTo(3, 13.4, 3, 10.6)
        ctx.closePath()
        if (!thin) ctx.fill()
        ctx.stroke()
        ctx.beginPath()
        ctx.arc(11.4, 9.6, 2.1, -Math.PI / 2, Math.PI / 2)
        ctx.stroke()

        // the steam, uncovered from the cup up
        if (steam <= 0.01) return
        ctx.beginPath()
        ctx.rect(0, 5.4 - 5.4 * steam, 16, 5.4 * steam)
        ctx.clip()
        ctx.lineWidth = thin ? 1.05 : 1.5
        for (const x of [4.8, 8.8]) {
            ctx.beginPath()
            ctx.moveTo(x, 4.4)
            ctx.quadraticCurveTo(x - 1.1, 3.5, x, 2.7)
            ctx.quadraticCurveTo(x + 1.1, 1.9, x, 1.1)
            ctx.stroke()
        }
    }
}
