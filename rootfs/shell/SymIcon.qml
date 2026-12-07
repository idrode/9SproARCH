// A MacTahoe symbolic icon (icons/<name>.svg, white) tinted with `color`.
// The SVGs are white, so colorization multiplies them by the colour and
// keeps their own transparency (dim signal bars, slashed mic). The colour
// can be animated like a Text's.
import QtQuick
import QtQuick.Effects

Item {
    id: root
    property string name
    property color color: Theme.fg
    property int size: 24

    implicitWidth: size
    implicitHeight: size

    Image {
        id: img
        anchors.fill: parent
        source: root.name ? Qt.resolvedUrl("icons/" + root.name + ".svg") : ""
        // rendered at the panel's pixel size (Hyprland scale 2), not scaled up
        sourceSize: Qt.size(root.size * 2, root.size * 2)
        fillMode: Image.PreserveAspectFit
        smooth: true
        visible: false
    }
    MultiEffect {
        anchors.fill: parent
        source: img
        colorization: 1.0
        colorizationColor: root.color
    }
}
