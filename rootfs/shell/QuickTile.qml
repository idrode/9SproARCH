// Quick settings button (QuickPanel.qml), in the style of the laptop
// island's access pills (AccessPill: calendar, volume, wifi, Tailscale):
// a squircle (rounded, not a circle) with only an icon, a 1 px border, and
// on press it lightens and grows a little (the island's hover).
//   kind "mint"  (calendar / volume): on = mint with a black icon
//   kind "white" (wifi):              on = white with a #121212 icon
//   kind "vpn"   (Tailscale):         on = dark green, white icon and border
//   kind "action" (Hyprland):         always white; armed (waiting for a
//                                     second tap) = mint plus a mint ring
//   off: dark, grey icon, hairline border, rounder (a pill); unavailable: dimmed
// icon: a symbolic icon (SymIcon.qml); glyph: one that draws itself, and moves
// when it is tapped (WifiIcon.qml...).
// label is kept for the code's sake only: the buttons show no text.
import QtQuick

Rectangle {
    id: tile
    property string icon
    property string label
    property string line: ""         // its icon in thin line (Material Symbols), in the "negro" theme
    readonly property bool thin: line !== "" && Theme.mango
    property string kind: "mint"
    property bool active: false
    property bool available: true    // false: no backend yet, dimmed
    property Component glyph: null   // an icon that draws itself, instead of icon (WifiIcon.qml)
    property bool armed: false       // power button waiting for the second tap
    property real ratio: 0.62        // height / width
    property real stretch: 0         // extra height while the panel is pulled past its end
    property bool caption: false     // its name under it (the card theme; the grid leaves room)
    property int iconSize: 40
    property bool holdable: false    // long press, let go in place: opens its own panel (held)
    property bool movable: false     // long press and drag: another place (points in window coordinates)
    property bool fader: false       // long press: the finger sets a level (faderBegin...); sideways it still moves the button
    signal tapped()
    signal held()
    signal dragBegin(point p)
    signal dragMove(point p)
    signal dragEnd()
    signal dragCancel()
    signal faderBegin(point p)
    signal faderMove(point p)
    signal faderEnd(bool cancelled)

    readonly property bool on: kind === "action" || active || armed
    // neo: a colour for each kind; off is white, not available is grey
    readonly property color bg: Theme.neo && !available ? Theme.qsNone
                              : armed ? Theme.qsArmed
                              : !on ? Theme.qsOff
                              : Theme.neo && kind === "action" ? Theme.qsAction
                              : kind === "white" || kind === "action" ? Theme.qsWhite
                              : kind === "vpn" ? Theme.qsVpnOn
                              : Theme.qsMint
    readonly property color ink: Theme.glass ? (!available ? "#8a8a90" : on ? "#101012" : Theme.tone("#ffffff"))
                               : armed ? Theme.qsMintInk
                               : !on ? (available ? Theme.qsOffInk : Theme.pick(Theme.qsOffInk, "#808080"))
                               : kind === "white" || kind === "action" ? Theme.qsWhiteInk
                               : kind === "vpn" ? Theme.qsRowInk
                               : Theme.qsMintInk
    readonly property color edge: !on ? Theme.qsHairline : kind === "vpn" ? Theme.qsWhite : bg

    // a little wider than tall (width set by the grid); on, a squircle;
    // off, round at the ends
    implicitHeight: Math.max(56, Math.round(width * ratio)) + stretch
    property real roundness: on ? 0.32 : 0.5
    Behavior on roundness { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
    radius: Theme.r(Math.min(width, height) * roundness)
    color: Theme.mango && !on && tap.pressed && available ? Theme.tone("#29ffffff") : Theme.glass ? (tap.pressed ? Qt.lighter(bg, 1.25) : bg) : tap.pressed && available && !Theme.neo ? Qt.lighter(bg, 1.35) : bg
    border.width: Theme.mango ? (on ? 0 : 1) : Theme.glass ? 0 : Theme.line(1)
    GlassEdge { sunken: tap.pressed; drop: 3; shadow: "#000000" }
    border.color: Theme.edge(edge)
    // neo: pressed, it sinks onto its shadow
    readonly property real sunk: Theme.hard && tap.pressed && !tap.lifted && available ? 4 : 0
    HardShadow { off: 5 - tile.sunk; visible: Theme.hard && tile.available }
    transform: Translate { x: tile.sunk; y: tile.sunk }
    // the shape says it too: a pill while off, squarer when on
    Behavior on radius { enabled: Theme.mango && tile.stretch === 0; NumberAnimation { duration: 320; easing.type: Easing.OutBack } }
    Behavior on color { ColorAnimation { duration: 140 } }
    Behavior on border.color { ColorAnimation { duration: 140 } }
    opacity: available || Theme.neo ? 1 : 0.4

    scale: tap.fading ? 1 : tap.lifted ? 1.12 : tap.pressed && available && !Theme.neo ? 1.06 : 1
    Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

    // ring outside the button while armed (the island's focus ring)
    Rectangle {
        anchors.fill: parent
        anchors.margins: -4
        radius: parent.radius + 4
        color: "transparent"
        border.width: 2
        border.color: Theme.qsMint
        visible: !Theme.neo
        opacity: tile.armed ? 1 : 0
        scale: tile.armed ? 1 : 0.94
        Behavior on opacity { NumberAnimation { duration: 160 } }
        Behavior on scale   { NumberAnimation { duration: 220; easing.type: Easing.OutBack } }
    }

    SymIcon {
        visible: !tile.glyph || tile.thin
        line: tile.line
        weight: tile.on ? 400 : 300     // dark on light looks thinner
        anchors.centerIn: parent
        name: tile.icon
        size: tile.thin ? 30 : tile.iconSize
        color: tile.ink
        Behavior on color { ColorAnimation { duration: 140 } }
    }
    Loader {
        anchors.centerIn: parent
        sourceComponent: tile.thin ? null : tile.glyph
        scale: tile.iconSize / 40
    }
    Text {
        visible: tile.caption
        anchors { top: parent.bottom; topMargin: 5; horizontalCenter: parent.horizontalCenter }
        width: parent.width + 8
        horizontalAlignment: Text.AlignHCenter
        elide: Text.ElideRight
        text: tile.label
        color: Theme.qsInk
        font { family: Theme.font; pixelSize: 12 }
    }
    // A MouseArea, as in the dock: after a long press it keeps the touch, so
    // the finger can drag the button; before it, a pull still moves the panel
    // (QuickDrag.qml takes the touch over).
    MouseArea {
        id: tap
        anchors.fill: parent
        property bool lifted: false
        property bool moved: false
        property bool fading: false
        property point from
        pressAndHoldInterval: 380
        preventStealing: lifted
        function at(m) { return mapToItem(null, m.x, m.y) }
        onPressed: m => { lifted = false; moved = false; fading = false; from = at(m) }
        onPressAndHold: m => {
            const f = tile.fader && tile.available
            if (!tile.movable && !tile.holdable && !f) return
            lifted = true
            from = at(m)
            if (f) { fading = true; tile.faderBegin(from); return }
            if (tile.movable) tile.dragBegin(from)
        }
        onPositionChanged: m => {
            if (!lifted) return
            const p = at(m)
            if (fading) {
                const dx = Math.abs(p.x - from.x), dy = Math.abs(p.y - from.y)
                if (!moved && tile.movable && dx > 40 && dx > 2 * dy) {
                    fading = false
                    tile.faderEnd(true)
                    tile.dragBegin(from)
                } else {
                    if (dy > 12) moved = true       // on the level for good
                    if (moved) tile.faderMove(p)
                    return
                }
            }
            if (!tile.movable) return
            if (!moved && Math.hypot(p.x - from.x, p.y - from.y) < 10) return
            moved = true
            tile.dragMove(p)
        }
        onReleased: {
            if (!lifted) return
            const wasMoved = moved
            lifted = false
            if (fading) { fading = false; tile.faderEnd(false); return }
            if (tile.movable) tile.dragEnd()
            if (!wasMoved && tile.holdable && tile.available) tile.held()
        }
        onCanceled: { if (fading) { fading = false; tile.faderEnd(false) } else if (lifted && tile.movable) tile.dragCancel(); lifted = false }
        onClicked: if (tile.available) tile.tapped()      // not after a long press
    }
}
