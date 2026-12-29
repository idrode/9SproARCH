// A ring that fills up with an icon inside, its value under it: memory, disk
// and battery in the system panel (FetchPanel.qml).
import QtQuick
import QtQuick.Shapes

Item {
    id: g
    property real frac: 0
    property string icon
    property string title
    property string hint
    property real k: 1               // Rise.qml
    property color tint: Theme.qsMint
    implicitHeight: 124
    opacity: Math.min(1, k)

    Item {
        id: ring
        anchors.horizontalCenter: parent.horizontalCenter
        width: 76; height: 76
        scale: 0.7 + 0.3 * g.k
        component Arc: ShapePath {
            property real sweep: 270
            fillColor: "transparent"; strokeWidth: Theme.hue(2.5, 8); capStyle: ShapePath.RoundCap
            PathAngleArc { centerX: 38; centerY: 38; radiusX: 33; radiusY: 33; startAngle: 135; sweepAngle: sweep }
        }
        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            Arc { strokeColor: Theme.hue("#33ffffff", Theme.win("#33ffffff", Theme.pick("#3a3a3c", "#dcdcdc"))) }
            Arc { strokeColor: Theme.neo ? Theme.ink : g.tint; sweep: Math.max(0.1, 270 * Math.min(1, g.frac) * Math.max(0, g.k)) }
        }
        Text {
            anchors.centerIn: parent
            text: g.icon
            renderType: Text.NativeRendering
            color: Theme.qsRowInk
            font { family: Theme.icons; pixelSize: 30; variableAxes: ({ "FILL": Theme.hue(0, 1), "wght": Theme.hue(300, 700), "opsz": 24 }) }
        }
        Label {
            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: -5 }
            text: Math.round(g.frac * 100) + "%"
            font { pixelSize: 13; weight: Font.Bold }
            color: Theme.qsRowInk
        }
    }
    Label { id: t1; anchors { horizontalCenter: parent.horizontalCenter; top: ring.bottom; topMargin: 9 }
            text: g.title; font.pixelSize: 14; color: Theme.qsRowInk }
    Label { anchors { horizontalCenter: parent.horizontalCenter; top: t1.bottom; topMargin: 1 }
            text: g.hint; font { pixelSize: 12; weight: Font.Normal } color: Theme.qsRowInkDim }
}
