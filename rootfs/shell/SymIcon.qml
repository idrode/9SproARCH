// A MacTahoe symbolic icon (icons/<name>.svg, white) tinted with `color`.
// The SVGs are white, so colorization multiplies them by the colour and
// keeps their own transparency (dim signal bars, slashed mic). The colour
// can be animated like a Text's.
import QtQuick
import QtQuick.Effects

Item {
    id: root
    property string name
    property string line: ""     // a Material Symbol instead, in thin line, in the "negro" theme
    property int weight: 300
    readonly property bool thin: line !== "" && Theme.mango
    property color color: Theme.fg
    property int size: 24

    implicitWidth: size
    implicitHeight: size

    Image {
        id: img
        anchors.fill: parent
        source: root.name && !root.thin ? Qt.resolvedUrl("icons/" + root.name + ".svg") : ""
        // rendered at the panel's pixel size (Hyprland scale 2), not scaled up
        sourceSize: Qt.size(root.size * 2, root.size * 2)
        fillMode: Image.PreserveAspectFit
        smooth: true
        visible: false
    }
    Text {
        visible: root.thin
        anchors.centerIn: parent
        renderType: Theme.pad ? Text.NativeRendering : Text.QtRendering     // solid ones show cuts otherwise (Badge.qml)
        text: root.thin ? root.line : ""
        color: root.color
        font { family: Theme.icons; pixelSize: root.size; variableAxes: ({ "FILL": Theme.pad ? 1 : 0, "wght": Theme.pad ? 500 : root.weight, "opsz": 40 }) }
    }
    MultiEffect {
        visible: !root.thin
        anchors.fill: parent
        source: img
        colorization: 1.0
        colorizationColor: root.color
    }
}
