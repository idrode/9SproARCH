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

    // Quick settings palette, taken from the laptop's island (its M3.qml,
    // dark theme), but the panel and its cards all black, mint accent.
    readonly property color qsPanel:        "#000000"   // all black (user request)
    readonly property color qsCard:         "#000000"   // cards: black too, only spacing
    readonly property color qsButton:       "#242827"   // buttons, rows (level 2)
    readonly property color qsTrack:        "#2e3331"   // slider track (level 3)
    readonly property color qsInk:          "#e4e8e6"
    readonly property color qsInkVariant:   "#94a09b"
    readonly property color qsAccent:       "#00ffb7"   // the island's mint
    readonly property color qsAccentContainer: Qt.rgba(0, 1, 0.718, 0.14)
    // Buttons: the island's access pills (calendar / volume: mint with a
    // black icon; wifi: white with a #121212 icon; Tailscale: dark green
    // with a white icon and border; off: dark, grey icon, hairline border).
    readonly property color qsMint:         "#00ffb7"
    readonly property color qsMintInk:      "#000000"
    readonly property color qsWhite:        "#ffffff"
    readonly property color qsWhiteInk:     "#121212"
    readonly property color qsVpnOn:        "#0d1a0d"
    readonly property color qsOff:          "#1a1a1a"
    readonly property color qsOffInk:       "#666666"
    readonly property color qsHairline:     "#333333"
    readonly property color qsShadow:       "#80000000"
    readonly property int   qsCardRadius:   20
    readonly property int   qsButtonRadius: 18

    // CPU / memory colours by threshold (the laptop's M3.cpuLine & co.):
    // blue, yellow past 50 / 60 %, red past 80 / 85 %
    function cpuLine(v) { return v > 80 ? "#f87171" : v > 50 ? "#fbbf24" : "#7dd3fc" }
    function cpuFill(v) { return v > 80 ? "#dc2626" : v > 50 ? "#f59e0b" : "#0ea5e9" }
    function memLine(v) { return v > 85 ? "#f87171" : v > 60 ? "#fbbf24" : "#a5f3fc" }
    function memFill(v) { return v > 85 ? "#dc2626" : v > 60 ? "#f59e0b" : "#06b6d4" }

    readonly property string font:     "Roboto"
    readonly property string icons:    "Material Symbols Rounded"

    readonly property int barHeight:   60   // tall enough for the island (48 px)
    readonly property int barTop:      8    // extra room above the bar's content
    // The closed island (Island.qml): its size and how far left of the
    // centre it sits. The pull zones of the app drawer (left) and quick
    // settings (right) end at its edges.
    readonly property int islandWidth:  180
    readonly property int islandHeight: 48
    readonly property int islandShift:  -20
    function islandLeft(screenW)  { return screenW / 2 + islandShift - islandWidth / 2 }
    function islandRight(screenW) { return screenW / 2 + islandShift + islandWidth / 2 }
    readonly property int barText:     13   // default size of Label (whole shell)
    readonly property int barIcon:     17   // default size of Icon (whole shell)
    // The status bar's own text and glyphs: kitty's font (Nerd Font icons).
    readonly property string barFont:  "CaskaydiaCove NF"
    readonly property int barFontSize: 16
    readonly property int barGlyph:    19
    readonly property int barPad:      14   // side margins, away from the rounded corners

    // An app fullscreen (three fingers up) on the shown workspace: the
    // bottom bars step aside (the status bar and the island stay).
    readonly property bool appFullscreen: Hyprland.focusedWorkspace ? Hyprland.focusedWorkspace.hasFullscreen : false
    // Status bar hidden: the app drawer and quick settings pull from a strip
    // this tall at the top edge (10 px was too thin to catch a finger).
    readonly property int edgePull:    22

    // Gestures (Gestures.qml, NavBar.qml).
    readonly property int navHeight:   18   // bottom bar with the pill (reserved)
    readonly property int edgeWidth:   14   // touch strip on the left/right edges (back)

    readonly property int appIcon:     52   // app drawer
    // Dock on the home screen (Dock.qml).
    readonly property int dockIcon:    60
    readonly property int dockPitch:   103  // an icon and its gap; less when they do not fit
    readonly property int dockPad:     8
    readonly property int dockMaxWidth: 534
    readonly property int dockHeight:  86
    readonly property int dockMargin:  14   // gap above the bottom bar
    readonly property color dockBg:    "#cc121214"

    // Android-like motion: fast out, slow in.
    readonly property int animFast:    150
    readonly property int animNormal:  250
    readonly property int animMorph:   420   // island grow (with overshoot)
    readonly property int animShrink:  300
}
