// An icon in a squircle, as the quick settings' buttons (QuickTile.qml):
// thick icon, "mint" or "white" with black on it, or "dark" (off). For the
// panels: settings, volume, system, profile and power. `k` 0..1 brings it in
// (Rise.qml): it pops up from small and round to its shape.
import QtQuick

Rectangle {
    id: bd
    property string icon             // Material Symbols, thick
    property string sym              // or icons/<sym>.svg
    property string nerd             // or a Nerd Font glyph
    property Component glyph: null   // or one that draws itself; its colour: parent.ink
    property string kind: "dark"
    property int size: 46
    property bool pressed: false
    property real k: 1
    readonly property color ink: Theme.thin ? (kind === "mint" ? Theme.sky : Theme.tone("#ffffff")) : kind === "dark" ? Theme.qsRowInk : "#101012"

    implicitWidth: size; implicitHeight: size
    width: size; height: size
    radius: Theme.r(size * (0.34 + 0.16 * Math.max(pressed ? 1 : 0, 1 - Math.min(1, k))))
    Behavior on radius { enabled: bd.k >= 1; NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
    color: Theme.thin ? "transparent" : kind === "mint" ? Theme.qsMint : kind === "white" ? Theme.qsWhite : Theme.win("#2effffff", Theme.pick("#3a3a3c", "#ffffff"))
    Behavior on color { ColorAnimation { duration: 180 } }
    border { width: Theme.line(0); color: Theme.ink }
    scale: 0.4 + 0.6 * k

    Text {
        visible: bd.icon !== ""
        anchors.centerIn: parent
        text: bd.icon
        renderType: Text.NativeRendering     // the thick ones show cuts where their strokes cross otherwise
        color: bd.ink
        font { family: Theme.icons; pixelSize: Math.round(bd.size * 0.6)
               variableAxes: ({ "FILL": (Theme.thin ? 0 : 1), "wght": (Theme.thin ? 300 : 700), "opsz": 24 }) }
    }
    BarGlyph { visible: bd.nerd !== ""; anchors.centerIn: parent; text: bd.nerd; font.pixelSize: Math.round(bd.size * 0.58); color: bd.ink }
    Loader {
        active: bd.sym !== ""
        anchors.centerIn: parent
        sourceComponent: SymIcon { name: bd.sym; size: Math.round(bd.size * 0.6); color: bd.ink }
    }
    Loader {
        readonly property color ink: bd.ink
        active: bd.glyph !== null
        anchors.centerIn: parent
        sourceComponent: bd.glyph
        scale: bd.size * 0.62 / 40       // they are drawn at 40
    }
}
