// A small line of the last 24 h, with a soft fill under it.
import QtQuick
import QtQuick.Shapes

Item {
    id: sp
    property var values: null
    property color color: "#ffffff"
    readonly property var pts: {
        const v = values
        if (!v || v.length < 2 || width < 4 || height < 4) return []
        const lo = Math.min(...v), hi = Math.max(...v), h = height - 4
        return v.map((y, i) => Qt.point(i / (v.length - 1) * width, 2 + (hi > lo ? (hi - y) / (hi - lo) : 0.5) * h))
    }
    Shape {
        anchors.fill: parent
        visible: sp.pts.length > 1
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeWidth: -1
            fillGradient: LinearGradient {
                y1: 0; y2: sp.height
                GradientStop { position: 0; color: Qt.rgba(sp.color.r, sp.color.g, sp.color.b, 0.28) }
                GradientStop { position: 1; color: Qt.rgba(sp.color.r, sp.color.g, sp.color.b, 0) }
            }
            PathPolyline { path: sp.pts.length > 1 ? sp.pts.concat([Qt.point(sp.width, sp.height), Qt.point(0, sp.height), sp.pts[0]]) : [] }
        }
        ShapePath {
            strokeWidth: 1.8; strokeColor: sp.color; fillColor: "transparent"
            capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin
            PathPolyline { path: sp.pts }
        }
    }
}
