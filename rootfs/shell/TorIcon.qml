// Tor Browser's logo, for the Tor button: a disc, its right half in three rings.
// Turned on, it forms: the rings are drawn one after another from the inside
// out, then the left half closes the disc. While it still connects, a wave runs
// through the rings; connected, a small beat. Off, it is the still logo.
import QtQuick

Canvas {
    id: canvas

    property bool connecting: false
    property bool on: false
    property color color: "#ffffff"

    property real form: 1                // 0: nothing yet, 1: the whole logo
    property real wave: 0                // where the wave is, in turns
    property real waving: 0              // how much of it is seen
    readonly property bool busy: connecting && !forming.running
    property bool ready: false
    Component.onCompleted: { ready = true; waving = Qt.binding(() => busy ? 1 : 0) }

    implicitWidth: 40
    implicitHeight: 40

    onFormChanged: requestPaint()
    onWaveChanged: requestPaint()
    onWavingChanged: requestPaint()
    onColorChanged: requestPaint()

    onConnectingChanged: {
        if (!ready) return
        if (connecting) forming.restart()
        else Qt.callLater(giveUp)        // "on" may come just after
    }
    function giveUp() {
        if (!connecting && !on) { forming.stop(); form = 1 }
    }
    // connected before the logo was whole: the beat waits for it
    onOnChanged: if (ready && on && !forming.running) beat.restart()

    NumberAnimation {
        id: forming
        target: canvas; property: "form"
        from: 0; to: 1; duration: 1100
        onFinished: if (canvas.on) beat.restart()
    }
    Behavior on waving { NumberAnimation { duration: 260 } }
    NumberAnimation on wave {
        from: 0; to: 1; duration: 1300; loops: Animation.Infinite
        running: canvas.visible && (canvas.busy || canvas.waving > 0)
    }
    SequentialAnimation {
        id: beat
        NumberAnimation { target: canvas; property: "scale"; to: 1.16; duration: 130; easing.type: Easing.OutCubic }
        NumberAnimation { target: canvas; property: "scale"; to: 1; duration: 380; easing.type: Easing.OutBack }
    }

    // the stretch a..b of the animation, as 0..1, slowing down at its end
    function part(a, b) {
        const t = Math.max(0, Math.min(1, (form - a) / (b - a)))
        return 1 - Math.pow(1 - t, 3)
    }

    onPaint: {
        const ctx = getContext("2d")
        ctx.reset()
        ctx.translate(width / 2, height / 2)
        const s = Math.min(width, height) * 0.44 / 12
        ctx.scale(s, s)                  // the logo's radius is 12
        ctx.strokeStyle = canvas.color
        ctx.fillStyle = canvas.color

        const top = -Math.PI / 2
        ctx.lineWidth = 2.18
        for (let i = 0; i < 3; i++) {
            const p = part(i * 0.16, i * 0.16 + 0.36)
            if (p <= 0) continue
            const lit = 0.5 + 0.5 * Math.cos(2 * Math.PI * (wave - i / 3))
            ctx.globalAlpha = 1 - 0.75 * waving * (1 - lit)
            ctx.beginPath()
            ctx.arc(0, 0, 3.64 + 3.635 * i, top, top + Math.PI * p)
            ctx.stroke()
        }

        // the left half, going on from where the outer ring ends
        const half = part(0.6, 1)
        if (half <= 0) return
        ctx.globalAlpha = 1
        ctx.beginPath()
        ctx.moveTo(0, 0)
        ctx.arc(0, 0, 12, -top, -top + Math.PI * half)
        ctx.closePath()
        ctx.fill()
    }
}
