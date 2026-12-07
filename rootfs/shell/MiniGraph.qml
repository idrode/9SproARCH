// Small history graph (a line with a fading fill below), from the laptop
// island's MiniGraph.qml. Used by SysMiniGraphs.qml.
import QtQuick

Canvas {
    id: canvas

    property var values: []              // history, oldest first
    property real maxValue: 100
    property color lineColor: Theme.cpuLine(0)
    property color fillColor: Theme.cpuFill(0)
    property real lineWidth: 1.2
    property bool fillArea: true

    implicitWidth: 20
    implicitHeight: 18

    onValuesChanged: requestPaint()
    onLineColorChanged: requestPaint()
    onFillColorChanged: requestPaint()

    onPaint: {
        const ctx = getContext("2d")
        ctx.clearRect(0, 0, width, height)
        if (!values || values.length < 2) return

        const w = width, h = height, n = values.length
        const stepX = w / (n - 1)

        ctx.beginPath()
        ctx.lineWidth = lineWidth
        ctx.strokeStyle = lineColor
        ctx.lineJoin = "round"
        for (let i = 0; i < n; i++) {
            const x = i * stepX
            const y = h - Math.min(values[i], maxValue) / maxValue * h
            if (i === 0) ctx.moveTo(x, y)
            else ctx.lineTo(x, y)
        }
        ctx.stroke()

        if (fillArea) {
            ctx.lineTo(w, h)
            ctx.lineTo(0, h)
            ctx.closePath()
            const grad = ctx.createLinearGradient(0, 0, 0, h)
            grad.addColorStop(0.0, Qt.rgba(fillColor.r, fillColor.g, fillColor.b, 0.55))
            grad.addColorStop(1.0, Qt.rgba(fillColor.r, fillColor.g, fillColor.b, 0.0))
            ctx.fillStyle = grad
            ctx.fill()
        }
    }
}
