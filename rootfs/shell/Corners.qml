// "negro": four orange corners just outside what has the focus, a card
// (FocusRing.qml) the open island (Island.qml)
// or the dock (Dock.qml).
import QtQuick
import QtQuick.Shapes

Item {
    id: cs
    property real radius: 24        // of what they hold
    property real gap: 3            // how far out of it
    property bool on: false      // off since negro is iPad-like (2027-01-01)
    Repeater {
        model: cs.on ? 4 : 0
        Shape {
            id: corner
            required property int index
            readonly property bool atRight: index === 1 || index === 2
            readonly property bool atBottom: index > 1
            readonly property real r: cs.radius + 3
            width: r + 12; height: width
            x: atRight ? cs.width + cs.gap - width : -cs.gap
            y: atBottom ? cs.height + cs.gap - height : -cs.gap
            rotation: index * 90
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeColor: Theme.orange; strokeWidth: 2; fillColor: "transparent"; capStyle: ShapePath.RoundCap
                startX: 0; startY: corner.width
                PathLine { x: 0; y: corner.r }
                PathArc { x: corner.r; y: 0; radiusX: corner.r; radiusY: corner.r }
                PathLine { x: corner.width; y: 0 }
            }
        }
    }
}
