// Tall slider (Control Centre style): fills up from the bottom, the icon
// sits at the bottom. Drag anywhere on it; reports 0..1 while dragging.
import QtQuick

Rectangle {
    id: slider
    property real value: 0.5
    property string icon
    signal moved(real v)

    radius: Theme.r(22)
    color: Theme.tile
    clip: true

    Rectangle {
        anchors.bottom: parent.bottom
        width: parent.width
        height: Math.max(parent.width, parent.height * slider.value)
        radius: parent.radius
        color: Theme.tileOn
        Behavior on height {
            enabled: !drag.pressed
            NumberAnimation { duration: Theme.animFast; easing.type: Easing.OutCubic }
        }
    }
    Icon {
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 14 }
        text: slider.icon
        font.pixelSize: 22
        color: Theme.fg
    }
    MouseArea {
        id: drag
        anchors.fill: parent
        preventStealing: true          // not the panel's own drag
        function set(y) {
            const v = Math.max(0, Math.min(1, 1 - y / height))
            slider.value = v
            slider.moved(v)
        }
        onPressed: mouse => set(mouse.y)
        onPositionChanged: mouse => { if (pressed) set(mouse.y) }
    }
}
