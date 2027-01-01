// The torch's fader (QuickPanel.qml): a long press on the torch button makes
// it grow down to three times its height, and the same finger, or another
// touch while it stays open, sets the level. The lit part keeps the button's
// height at the lowest level, with the icon on it.
import QtQuick

Item {
    id: root
    anchors.fill: parent
    property bool isOpen: false
    readonly property bool shown: isOpen || e > 0.001
    property real e: isOpen ? 1 : 0
    Behavior on e { NumberAnimation { duration: 260; easing.type: root.isOpen ? Easing.OutBack : Easing.OutCubic; easing.overshoot: 0.9 } }
    property rect from: Qt.rect(0, 0, 0, 0)     // the button, in the window
    readonly property real tall: from.height * 3
    readonly property real thick: Math.min(from.width, from.height)     // the pill.s thickness
    readonly property real travel: tall - thick
    property real fromLevel: 0
    property real fromY: 0
    property bool held: false
    property bool wasOn: false

    function begin(tile, p) {
        const a = tile.mapToItem(root, 0, 0)
        from = Qt.rect(a.x, a.y, tile.width, tile.height)
        isOpen = true; held = true
        fromY = p.y; fromLevel = Torch.level
        wasOn = Torch.on
        Torch.set(true)
        idle.stop()
    }
    // relative: the finger is on the button, not on the level
    function move(p) { Torch.setLevel(fromLevel - (p.y - fromY) / travel) }
    function end() { held = false; idle.restart() }
    // the finger went sideways: the button is being moved
    function cancel() { Torch.set(wasOn); dismiss() }
    function dismiss() { held = false; isOpen = false; idle.stop() }
    Timer { id: idle; interval: 1500; onTriggered: root.dismiss() }

    MouseArea { anchors.fill: parent; enabled: root.isOpen; visible: root.isOpen; preventStealing: true; onPressed: root.dismiss() }

    Rectangle {
        id: body
        visible: root.shown
        x: root.from.x + (root.from.width - width) / 2
        width: root.from.width + (root.thick - root.from.width) * Math.max(0, Math.min(1, root.e))
        height: root.from.height + root.travel * root.e
        // no room below (a low row, the screen on its side): it moves up
        y: root.from.y - Math.max(0, root.from.y + root.tall + 12 - root.height) * Math.min(1, root.e)
        radius: Theme.r(Math.min(width, height) / 2)
        color: Theme.mango ? Theme.slabTop : Theme.glass ? "#2a2a2c" : Theme.qsOff
        border { width: Theme.line(1); color: Theme.edge(Theme.qsHairline) }
        HardShadow { off: 5; visible: Theme.hard }

        Rectangle {
            id: lit
            readonly property real inset: Theme.hue(5, 0)
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: inset }
            height: Math.min(body.height, root.thick + (body.height - root.thick) * Torch.level) - 2 * inset
            radius: Theme.hue(Math.min(width, height) / 2, body.radius)
            color: Torch.on ? Theme.hue(Theme.orange, Theme.qsMint) : "transparent"
            border { width: Theme.line(0); color: Theme.ink }
        }
        SymIcon {
            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: (root.thick - height) / 2 }
            name: "flashlight-bold"; line: "flashlight_on"
            size: Theme.hue(30, 40)
            color: Torch.on ? Theme.qsMintInk : Theme.qsOffInk
        }
        MouseArea {
            anchors.fill: parent
            enabled: root.isOpen
            preventStealing: true
            function put(y) { Torch.setLevel(1 - y / root.travel) }
            onPressed: m => { idle.stop(); put(m.y) }
            onPositionChanged: m => { if (pressed) put(m.y) }
            onReleased: idle.restart()
            onCanceled: idle.restart()
        }
    }
}
