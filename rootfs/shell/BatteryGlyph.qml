// The battery in the style of WifiIcon.qml / CellIcon.qml: a solid rounded
// body, dim where it is empty, so the fill follows the exact level.
// numberK 0..1 fades in the percentage, black, inside the body (no sign);
// the empty part gets lighter with it so the number reads on both.
import QtQuick

Canvas {
    id: root
    property real scale_: 1
    property real pct: Status.batteryPct
    property real numberK: 0
    property color color: Theme.fg      // always white, whatever the level
    Behavior on pct { NumberAnimation { duration: Theme.animNormal; easing.type: Easing.OutCubic } }

    implicitWidth: 26 * scale_
    implicitHeight: 12 * scale_

    onPctChanged: requestPaint()
    onColorChanged: requestPaint()
    onNumberKChanged: requestPaint()

    Text {
        visible: root.numberK > 0
        opacity: root.numberK
        width: root.width * 22.5 / 26; height: root.height
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        text: Math.round(Status.batteryPct)
        color: Theme.pick("#000000", "#ffffff")
        font { family: "Oswald"; pixelSize: 11 * root.scale_; weight: Font.DemiBold }   // the lock screen clock's
    }

    onPaint: {
        const ctx = getContext("2d")
        ctx.reset()
        ctx.scale(width / 26, height / 12)
        ctx.fillStyle = root.color

        // empty body and the tip
        ctx.globalAlpha = 0.35 + 0.25 * root.numberK
        ctx.beginPath()
        ctx.roundedRect(0, 0, 22.5, 12, 4, 4)
        ctx.fill()
        ctx.globalAlpha = pct >= 99.5 ? 1 : 0.35
        ctx.beginPath()
        ctx.roundedRect(23.7, 3.6, 2, 4.8, 1, 1)
        ctx.fill()

        // the charge, cut by the body's own round corners
        ctx.globalAlpha = 1
        ctx.beginPath()
        ctx.roundedRect(0, 0, 22.5, 12, 4, 4)
        ctx.clip()
        ctx.fillRect(0, 0, Math.max(1.5, 22.5 * pct / 100), 12)
    }
}
