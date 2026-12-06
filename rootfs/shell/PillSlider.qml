// Thick Android-style slider: the filled part grows from the left and the
// icon sits inside it (white fill, dark icon). Reports values 0..1 while dragging (moved).
import QtQuick

Rectangle {
    id: slider
    property real value: 0.5
    property string icon
    property real stretch: 0
    signal moved(real v)

    implicitHeight: 48 + stretch
    radius: height / 2
    color: Theme.tile
    clip: true

    Rectangle {
        height: parent.height
        width: Math.max(parent.height, parent.width * slider.value)
        radius: parent.radius
        color: Theme.btnOn
        Behavior on width {
            enabled: !drag.pressed
            NumberAnimation { duration: Theme.animFast; easing.type: Easing.OutCubic }
        }
    }
    Icon {
        anchors { left: parent.left; leftMargin: 13; verticalCenter: parent.verticalCenter }
        text: slider.icon
        font.pixelSize: 20
        color: Theme.btnOnText      // always over the (white) fill
    }
    MouseArea {
        id: drag
        anchors.fill: parent
        preventStealing: true
        function set(x) {
            const v = Math.max(0, Math.min(1, x / width))
            slider.value = v
            slider.moved(v)
        }
        onPressed: mouse => set(mouse.x)
        onPositionChanged: mouse => { if (pressed) set(mouse.x) }
    }
}
