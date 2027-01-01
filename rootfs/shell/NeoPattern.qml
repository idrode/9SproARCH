// The neo theme's own wallpaper (Wallpaper.qml), when no picture is chosen:
// white with a grid of dots and a few big shapes with hard shadows.
import QtQuick

Rectangle {
    id: root
    color: Theme.white

    component Block: Rectangle {
        border { width: 5; color: Theme.ink }
        HardShadow { off: 10 }
    }
    Canvas {            // painted once for each size
        anchors.fill: parent
        onPaint: {
            const c = getContext("2d")
            c.reset()
            c.fillStyle = "rgba(0, 0, 0, 0.22)"
            for (let y = 14; y < height; y += 28)
                for (let x = 14; x < width; x += 28) c.fillRect(x - 1.5, y - 1.5, 3, 3)
        }
    }
    Block { x: root.width * 0.58; y: root.height * 0.13; width: 190; height: 190; color: Theme.cyan; rotation: 12 }
    Block { x: -50; y: root.height * 0.27; width: 260; height: 120; color: Theme.mint; rotation: -8 }
    Block { x: root.width * 0.30; y: root.height * 0.46; width: 230; height: 150; color: Theme.cyan; rotation: 4 }
    Block { x: root.width * 0.70; y: root.height * 0.62; width: 220; height: 110; color: Theme.white; rotation: -14 }
    Block { x: root.width * 0.07; y: root.height * 0.70; width: 90; height: 90; color: Theme.neoOrange; rotation: 9 }
}
