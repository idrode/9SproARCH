// One edge (mint; in "negro" only its four corners, orange, that close on it) for the panel in focus, which slides and
// changes size from a panel to the next, as if it followed a mouse.
import QtQuick
import QtQuick.Shapes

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
    border { width: Theme.hue(0, Theme.pick(2, 8)); color: Theme.focus }
    readonly property real push: Theme.pick(0, 11)      // neo: a second, magenta shadow under the black one

    // "negro": the corners, a bit outside; they come from further out
    property real gap: 3
    NumberAnimation { id: grab; target: ring; property: "gap"; from: 16; to: 3; duration: 460; easing.type: Easing.OutBack; easing.overshoot: 1.6 }
    Repeater {
        model: Theme.mango ? 4 : 0
        Shape {
            id: corner
            required property int index
            readonly property bool atRight: index === 1 || index === 2
            readonly property bool atBottom: index > 1
            readonly property real r: ring.radius + 3
            width: r + 12; height: width
            x: atRight ? ring.width + ring.gap - width : -ring.gap
            y: atBottom ? ring.height + ring.gap - height : -ring.gap
            rotation: index * 90
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeColor: Theme.focus; strokeWidth: 2; fillColor: "transparent"; capStyle: ShapePath.RoundCap
                startX: 0; startY: corner.width
                PathLine { x: 0; y: corner.r }
                PathArc { x: corner.r; y: 0; radiusX: corner.r; radiusY: corner.r }
                PathLine { x: corner.width; y: 0 }
            }
        }
    }

    onWantChanged: {
        if (Theme.mango) grab.restart()
        go.stop()
        if (at) { from = Qt.rect(x - push, y - push, width, height); u = 0; at = want; go.start() }
        else { at = want; u = 1 }
    }
    Component.onCompleted: at = want
    NumberAnimation { id: go; target: ring; property: "u"; to: 1
                      duration: 420; easing.type: Easing.OutBack; easing.overshoot: 1.1 }
}
