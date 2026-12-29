// The "tarjeta" and "neo" themes: one mint edge for the panel in focus, which slides and
// changes size from a panel to the next, as if it followed a mouse.
import QtQuick

Rectangle {
    id: ring
    property var want: null         // what has the focus: a card or a panel
    property var at: null           // the one it is on, or going to
    property var rectOf: null       // where each one ends up
    property rect from
    property real u: 1              // 0 where it was .. 1 on `at`

    readonly property rect to: at && rectOf ? rectOf(at) : Qt.rect(0, 0, 0, 0)
    x: from.x + (to.x - from.x) * u + push
    y: from.y + (to.y - from.y) * u + push
    width: from.width + (to.width - from.width) * u
    height: from.height + (to.height - from.height) * u
    color: "transparent"
    border { width: Theme.pick(2, 8); color: Theme.pick("#00ffb7", Theme.magenta) }
    readonly property real push: Theme.pick(0, 11)      // neo: a second, magenta shadow under the black one

    onWantChanged: {
        go.stop()
        if (at) { from = Qt.rect(x - push, y - push, width, height); u = 0; at = want; go.start() }
        else { at = want; u = 1 }
    }
    Component.onCompleted: at = want
    NumberAnimation { id: go; target: ring; property: "u"; to: 1
                      duration: 420; easing.type: Easing.OutBack; easing.overshoot: 1.1 }
}
