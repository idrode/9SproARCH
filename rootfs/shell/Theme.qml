pragma Singleton

import Quickshell
import Quickshell.Hyprland
import QtQuick

// Colours, fonts and sizes shared by the phone shell. Sizes are in logical
// pixels: Hyprland runs the 1116x2480 panel at scale 2 (558x1240).
Singleton {
    readonly property color bg:        "#000000"   // OLED: black costs nothing
    readonly property color fg:        "#ffffff"
    readonly property color fgDim:     "#a0a0a0"
    readonly property color accent:    "#ff3b30"   // RedMagic red
    readonly property color warn:      "#ff9f0a"
    readonly property color ok:        "#34c759"

    // Island and its cards.
    readonly property color island:    "#121214"
    readonly property color islandEdge:"#2a2a2e"
    readonly property color tile:      "#202024"
    readonly property color tileOn:    "#0a84ff"   // iOS blue: quick settings on / filled
    // Quick settings (QuickPanel.qml): on = white with dark text.
    readonly property color btnOn:     "#ffffff"
    readonly property color btnOnText: "#121212"

    readonly property string font:     "Roboto"
    readonly property string icons:    "Material Symbols Rounded"

    readonly property int barHeight:   36
    readonly property int barTop:      8    // extra room above the bar's content
    readonly property int barText:     13   // default size of Label (whole shell)
    readonly property int barIcon:     17   // default size of Icon (whole shell)
    // The status bar's own text and glyphs: kitty's font (Nerd Font icons).
    readonly property string barFont:  "CaskaydiaCove NF"
    readonly property int barFontSize: 15
    readonly property int barGlyph:    18
    readonly property int barPad:      14   // side margins, away from the rounded corners

    // An app fullscreen (three fingers up) on the shown workspace: the
    // island and the bottom bars step aside (the status bar stays).
    readonly property bool appFullscreen: Hyprland.focusedWorkspace ? Hyprland.focusedWorkspace.hasFullscreen : false

    // Gestures (Gestures.qml, NavBar.qml).
    readonly property int navHeight:   18   // bottom bar with the pill (reserved)
    readonly property int edgeWidth:   14   // touch strip on the left/right edges (back)

    // Dock on the home screen (Dock.qml).
    readonly property int dockIcon:    52
    readonly property int dockSpacing: 18
    readonly property int dockPad:     14
    readonly property int dockHeight:  76
    readonly property int dockMargin:  14   // gap above the bottom bar
    readonly property color dockBg:    "#cc121214"

    // Android-like motion: fast out, slow in.
    readonly property int animFast:    150
    readonly property int animNormal:  250
    readonly property int animMorph:   420   // island grow (with overshoot)
    readonly property int animShrink:  300
}
