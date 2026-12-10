import QtQuick

// Permanent press log, one per shell window: which window Qt hands each
// press to. To catch the bug where the shell's widgets stop answering touch
// (Hyprland routes right, Qt delivers to another window). A passive
// PointHandler: it never takes the touch from the items below.
// Read it with: qs log | grep TOUCH
Item {
    id: tl
    property string name: ""
    anchors.fill: parent
    z: 100000

    function stamp() {
        const d = new Date()
        return d.toTimeString().slice(0, 8) + "." + String(d.getMilliseconds()).padStart(3, "0")
    }

    PointHandler {
        acceptedDevices: PointerDevice.TouchScreen
        onActiveChanged: {
            const p = point
            console.info("TOUCH", tl.stamp(), tl.name, active ? "press" : "release",
                         "id", p.id, Math.round(p.scenePosition.x) + "," + Math.round(p.scenePosition.y))
        }
        onCanceled: point => console.info("TOUCH", tl.stamp(), tl.name, "cancel", "id", point.id)
    }
}
