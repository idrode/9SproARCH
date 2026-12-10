// Quick settings button (QuickPanel.qml), in the style of the laptop
// island's access pills (AccessPill: calendar, volume, wifi, Tailscale):
// a squircle (rounded, not a circle) with only an icon, a 1 px border, and
// on press it lightens and grows a little (the island's hover).
//   kind "mint"  (calendar / volume): on = mint with a black icon
//   kind "white" (wifi):              on = white with a #121212 icon
//   kind "vpn"   (Tailscale):         on = dark green, white icon and border
//   kind "action" (power buttons):    always white; armed (waiting for the
//                                     second tap) = mint plus a mint ring
//   off: dark, grey icon, hairline border; unavailable: dimmed
// icon: a symbolic icon (SymIcon.qml); glyph: one that draws itself.
// label is kept for the code's sake only: the buttons show no text.
import QtQuick

Rectangle {
    id: tile
    property string icon
    property string label
    property string kind: "mint"
    property bool active: false
    property bool available: true    // false: no backend yet, dimmed
    property Component glyph: null   // an icon that draws itself, instead of icon (WifiIcon.qml)
    property bool armed: false       // power button waiting for the second tap
    property real stretch: 0         // extra height while the panel is pulled past its end
    property bool holdable: false    // long press opens its own panel (held)
    signal tapped()
    signal held()

    readonly property bool on: kind === "action" || active || armed
    readonly property color bg: armed ? Theme.qsMint
                              : !on ? Theme.qsOff
                              : kind === "white" || kind === "action" ? Theme.qsWhite
                              : kind === "vpn" ? Theme.qsVpnOn
                              : Theme.qsMint
    readonly property color ink: armed ? Theme.qsMintInk
                               : !on ? Theme.qsOffInk
                               : kind === "white" || kind === "action" ? Theme.qsWhiteInk
                               : kind === "vpn" ? Theme.qsWhite
                               : Theme.qsMintInk
    readonly property color edge: !on ? Theme.qsHairline : kind === "vpn" ? Theme.qsWhite : bg

    // a little wider than tall (width set by the grid); the island's
    // squircle: radius 16 on a 40 px pill
    implicitHeight: Math.max(56, Math.round(width * 0.62)) + stretch
    radius: Math.round(Math.min(width, height) * 0.4)
    color: tap.pressed ? Qt.lighter(bg, 1.35) : bg
    border.width: 1
    border.color: edge
    Behavior on color { ColorAnimation { duration: 140 } }
    Behavior on border.color { ColorAnimation { duration: 140 } }
    opacity: available ? 1 : 0.4

    scale: tap.pressed ? 1.06 : 1
    Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

    // ring outside the button while armed (the island's focus ring)
    Rectangle {
        anchors.fill: parent
        anchors.margins: -4
        radius: parent.radius + 4
        color: "transparent"
        border.width: 2
        border.color: Theme.qsMint
        opacity: tile.armed ? 1 : 0
        scale: tile.armed ? 1 : 0.94
        Behavior on opacity { NumberAnimation { duration: 160 } }
        Behavior on scale   { NumberAnimation { duration: 220; easing.type: Easing.OutBack } }
    }

    SymIcon {
        visible: !tile.glyph
        anchors.centerIn: parent
        name: tile.icon
        size: 30
        color: tile.ink
        Behavior on color { ColorAnimation { duration: 140 } }
    }
    Loader {
        anchors.centerIn: parent
        sourceComponent: tile.glyph
    }
    TapHandler {
        id: tap
        enabled: tile.available
        longPressThreshold: tile.holdable ? 0.45 : 0.8
        onTapped: tile.tapped()
        onLongPressed: if (tile.holdable) tile.held()
    }
}
