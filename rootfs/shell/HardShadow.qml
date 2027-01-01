// The shadow of neo and noctara (Theme.qml): a solid copy of the parent, moved
// down and right, no blur. As a child of a Rectangle (z -1: drawn under it); a
// parent that clips its children needs it beside it instead.
import QtQuick

Rectangle {
    property real off: 5
    z: -1
    visible: Theme.hard
    x: off; y: off
    width: parent ? parent.width : 0
    height: parent ? parent.height : 0
    color: Theme.sd(Theme.sShadow, Theme.ink)
}
