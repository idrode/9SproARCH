pragma Singleton

import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import QtQuick

// Colours, fonts and sizes shared by the phone shell. Sizes are in logical
// pixels: Hyprland runs the 1116x2480 panel at scale 2 (558x1240).
Singleton {
    id: root

    // ── The theme ───────────────────────────────────────────────────────
    // "negro" (black, round, mint) or "neo" (neobrutalism: square corners,
    // thick black lines, hard shadows, flat cyan and white). Chosen in the
    // settings (SettingsPanel.qml), kept in ~/.local/state/nx769j-theme,
    // which nx769j.lua, the keyboard and the lock screen read too.
    property string name: "negro"
    readonly property bool neo: name === "neo"
    // "tarjeta" and "negro": the black cards of QuickPanelCard.qml. Only
    // while the quick settings are up, so island and bars stay as they are
    property bool cardOpen: false
    property bool islandCard: false        // the island open (Island.qml): "negro" only
    readonly property bool glass: mango || !neo && cardOpen
    function win(c, other) { return glass ? c : other }
    // "negro" has colours of its own there, after github.com/yojeero/mango_astro:
    // pale cyan, orange, white and black, drawn with thin lines
    readonly property bool mango: name === "negro" && (cardOpen || islandCard)
    function hue(c, other) { return mango ? c : other }
    readonly property color slab:        "#f5000000"     // its cards
    readonly property color hair:        "#4dffffff"     // and its lines
    readonly property color sky:         "#74c9c6"
    readonly property color orange:      "#fb8b24"
    readonly property color focus:       neo ? magenta : name === "negro" ? orange : "#00ffb7"     // FocusRing.qml
    function setTheme(n) {
        if (n === name) return
        name = n
        themeFile.setText(n + "\n")
    }
    FileView {
        id: themeFile
        path: Quickshell.env("HOME") + "/.local/state/nx769j-theme"
        blockLoading: true          // the first frame is already right
        printErrors: false
        onLoaded: root.name = root.valid(text().trim())
        // Hyprland's borders and kitty's colours, once the file is there
        onSaved: Quickshell.execDetached(["sh", Quickshell.shellPath("scripts/nx769j-theme"), root.name])
    }
    Component.onCompleted: name = valid(themeFile.text().trim())
    // "tarjeta": negro, with mint and round corners in the quick settings
    function valid(n) { return n === "neo" || n === "tarjeta" ? n : "negro" }

    // what differs between both, where it is used
    function pick(black, brutal) { return neo ? brutal : black }
    function r(radius) { return neo ? 0 : radius }      // a corner
    function line(w)   { return neo ? 3 : w }           // a border's width
    function edge(c)   { return neo ? ink : c }         // and its colour
    readonly property color ink:         "#000000"
    // neo's palette: cyan, white and black, some mint, magenta only for
    // small things that must stand out. No reds, no pinks (user request).
    readonly property color cyan:        "#00ffff"
    readonly property color mint:        "#00ffb7"
    readonly property color magenta:     "#ff00ff"
    readonly property color magentaText: "#b000b0"      // to be read on white
    readonly property color white:       "#ffffff"
    // neo: one colour for each place
    readonly property color barBack:     cyan      // status bar, bottom bar
    readonly property color islandBack:  "#ffffff"
    readonly property color dockBack:    cyan
    readonly property color panelBack:   white      // behind the quick settings
    readonly property color drawerBack:  cyan
    readonly property color recentsBack: white
    readonly property color qsAction:    mint      // power and Hyprland buttons
    readonly property color qsNone:      "#dcdcdc"      // not available
    readonly property color qsArmed:     hue(orange, win("#00ffb7", pick(qsMint, magenta)))
    // rows, fields and quiet texts of the panels
    readonly property color qsRow:         hue("transparent", win("#1fffffff", pick("#3a3a3c", "#ffffff")))
    readonly property color qsTile:        hue("transparent", win("#1fffffff", pick("#1c1c1e", "#ffffff")))      // a row with a dark Badge.qml on it
    readonly property color qsRowPress:    hue("#29ffffff", win("#47ffffff", pick("#55555a", mint)))
    // a button that is not the main one (white in the others)
    readonly property color qsPlain:       hue("transparent", qsWhite)
    readonly property color qsPlainPress:  hue("#29ffffff", qsWhitePress)
    readonly property color qsPlainInk:    hue("#ffffff", qsWhiteInk)
    readonly property color qsRowInk:      win("#ffffff", pick("#ffffff", "#000000"))
    readonly property color qsRowInkDim:   win("#b8ffffff", pick(Qt.rgba(1, 1, 1, 0.6), Qt.rgba(0, 0, 0, 0.7)))
    readonly property color qsRowInkDim70: win("#ccffffff", pick(Qt.rgba(1, 1, 1, 0.7), Qt.rgba(0, 0, 0, 0.8)))
    readonly property color qsWhitePress:  win("#d6d6d6", pick("#d6d6d6", mint))
    readonly property color qsField:       win("#40000000", pick("#1d201f", "#ffffff"))
    readonly property color qsError:       hue(orange, win("#ffd166", pick("#ff6b6b", magentaText)))
    readonly property color qsFaint:       win("#808086", pick("#666666", "#6b6b6b"))
    readonly property color qsMuted:       win("#a0a0a6", pick("#888888", "#404040"))
    readonly property color qsSoft:        win("#c8c8cc", pick("#aaaaaa", "#000000"))
    readonly property color qsMintText:    pick(qsMint, ink)     // mint as text: black, to be read on white

    readonly property color bg:        pick("#000000", cyan)   // OLED: black costs nothing
    readonly property color fg:        pick("#ffffff", "#000000")
    readonly property color fgDim:     pick("#a0a0a0", "#333333")
    readonly property color accent:    pick("#ff3b30", magenta)   // RedMagic red
    readonly property color warn:      pick("#ff9f0a", cyan)
    readonly property color ok:        pick("#34c759", mint)

    // Island and its cards.
    readonly property color island:    pick("#121214", "#ffffff")
    readonly property color islandEdge:pick("#2a2a2e", "#000000")
    readonly property color tile:      pick("#202024", "#ffffff")
    readonly property color tileOn:    pick("#0a84ff", cyan)   // iOS blue: quick settings on / filled
    // Quick settings (QuickPanel.qml): on = white with dark text.
    readonly property color btnOn:     "#ffffff"
    readonly property color btnOnText: "#121212"

    // Quick settings palette, taken from the laptop's island (its M3.qml,
    // dark theme), but the panel and its cards all black, mint accent.
    readonly property color qsPanel:        win("#000000", pick("#000000", white))   // all black (user request)
    readonly property color qsCard:         pick("#000000", white)   // cards: black too, only spacing
    readonly property color qsButton:       hue("transparent", win("#33ffffff", pick("#242827", "#ffffff")))   // buttons, rows (level 2)
    readonly property color qsTrack:        hue("transparent", win("#33ffffff", pick("#2e3331", "#ffffff")))   // slider track (level 3)
    readonly property color qsInk:          win("#ffffff", pick("#e4e8e6", "#000000"))
    readonly property color qsInkVariant:   win("#d0d0d6", pick("#94a09b", "#404040"))
    readonly property color qsAccent:       hue(sky, win("#00ffb7", pick("#00ffb7", cyan)))   // the island's mint
    readonly property color qsAccentContainer: Qt.rgba(0, 1, 0.718, 0.14)
    // Buttons: the island's access pills (calendar / volume: mint with a
    // black icon; wifi: white with a #121212 icon; Tailscale: dark green
    // with a white icon and border; off: dark, grey icon, hairline border).
    readonly property color qsMint:         hue(sky, win("#00ffb7", pick("#00ffb7", cyan)))
    readonly property color qsMintInk:      win("#000000", "#000000")
    readonly property color qsWhite:        win("#ffffff", pick("#ffffff", cyan))
    readonly property color qsWhiteInk:     win("#000000", pick("#121212", "#000000"))
    readonly property color qsVpnOn:        hue(orange, win("#00ffb7", pick("#0d1a0d", mint)))
    readonly property color qsOff:          hue("transparent", win("#2effffff", pick("#1a1a1a", "#ffffff")))
    readonly property color qsOffInk:       win("#ffffff", pick("#666666", "#000000"))
    readonly property color qsHairline:     hue("#4dffffff", win("#24ffffff", pick("#333333", "#000000")))
    readonly property color qsShadow:       "#80000000"
    readonly property int   qsCardRadius:   20
    readonly property int   qsButtonRadius: 18

    // CPU / memory colours by threshold (the laptop's M3.cpuLine & co.):
    // blue, yellow past 50 / 60 %, red past 80 / 85 %
    function cpuLine(v) { return mango ? (v > 80 ? orange : "#ffffff") : neo ? (v > 80 ? magentaText : v > 50 ? "#6a006a" : ink)
                               : v > 80 ? "#f87171" : v > 50 ? "#fbbf24" : "#7dd3fc" }
    function cpuFill(v) { return neo ? (v > 80 ? magenta : v > 50 ? mint : cyan)
                               : v > 80 ? "#dc2626" : v > 50 ? "#f59e0b" : "#0ea5e9" }
    function memLine(v) { return mango ? (v > 85 ? orange : "#ffffff") : neo ? (v > 85 ? magentaText : v > 60 ? "#6a006a" : ink)
                               : v > 85 ? "#f87171" : v > 60 ? "#fbbf24" : "#a5f3fc" }
    function memFill(v) { return neo ? (v > 85 ? magenta : v > 60 ? mint : cyan)
                               : v > 85 ? "#dc2626" : v > 60 ? "#f59e0b" : "#06b6d4" }

    readonly property string font:     "Roboto"
    readonly property string textFont: glass ? font : barFont     // panel texts
    readonly property string icons:    "Material Symbols Rounded"

    readonly property int barHeight:   60   // tall enough for the island (48 px)
    readonly property int barTop:      8    // extra room above the bar's content
    // The closed island (Island.qml): its size and how far left of the
    // centre it sits. The pull zone of the quick settings (right)
    // ends at its edge.
    readonly property int islandWidth:  180
    readonly property int islandShort:  124      // "negro", with nothing to say: only its orange line
    readonly property int islandDot:    40       // at rest: a circle, between the clock and the icons
    // the circle pulled out, before the card: up to the icons' pill
    readonly property int islandLong:   Math.max(100, Math.min(248, islandRoom))
    property real islandRoom: 248                // how long it can get (StatusBar.qml says)
    property real islandStart: 230               // its edges as drawn (Island.qml says)
    property real islandEnd: 270
    property real barIconsX: 1000                // that pill's left edge (StatusBar.qml says)
    readonly property int barGap:       22      // clock, island, icons: between each two
    property real clockX: 100                    // the clock's pill (StatusBar.qml says)
    property real clockW: 80
    property bool clockOpen: false               // the calendar is out of it (ClockCard.qml)
    property bool islandStays: false             // left as a long capsule (Island.qml)
    property real islandMid: 250                 // its centre, still while it grows to both sides (StatusBar.qml says)
    readonly property int islandHeight: 48
    readonly property int islandShift:  -20
    function islandRight(screenW) { return Math.min(barIconsX, screenW) - 10 }    // the quick settings' pull zone starts here: the icons
    readonly property int barText:     13   // default size of Label (whole shell)
    readonly property int barIcon:     17   // default size of Icon (whole shell)
    // The status bar's own text and glyphs: kitty's font (Nerd Font icons).
    readonly property string barFont:  "CaskaydiaCove NF"
    readonly property int barFontSize: 16
    readonly property int barGlyph:    19
    // the bar's pills (BarPill.qml) keep the windows' distance to the sides of the
    // screen (StatusBar.qml says); the text and icons go inside them
    property real barEdge:             13
    readonly property int barPillPad:  12
    readonly property color barPill:   pick("#1c1e26", islandBack)     // kitty's background (dark-theme.auto.conf)
    readonly property real barPad:     barEdge + barPillPad

    // An app fullscreen (three fingers up) on the shown workspace: all
    // the bars stay, the bottom one too: its gestures work there as well.
    readonly property bool appFullscreen: Hyprland.focusedWorkspace ? Hyprland.focusedWorkspace.hasFullscreen : false
    // Status bar hidden: the quick settings pull from a strip
    // this tall at the top edge (10 px was too thin to catch a finger).
    readonly property int edgePull:    22

    // Gestures (Gestures.qml, NavBar.qml).
    readonly property int navHeight:   18   // bottom bar with the pill (reserved)
    readonly property int edgeWidth:   14   // touch strip on the left/right edges (back)

    readonly property int homeIcon:    76   // home screen, open folders (Home.qml) and app drawer: as in the dock
    // Dock (Dock.qml), like the iPad's: a plate that hugs its icons, 18 px
    // of it all round them, its corners concentric with theirs (17 + 18).
    readonly property int dockIcon:    76
    readonly property int dockPitch:   102  // an icon and its gap (26); less when they do not fit
    readonly property int dockPad:     5    // and half a gap: 18 at the ends
    readonly property int dockRadius:  35
    readonly property int dockMaxWidth: 534
    readonly property int dockHeight:  112
    readonly property int dockMargin:  14   // gap above the bottom bar
    readonly property color dockBg:    "#cc121214"

    // Android-like motion: fast out, slow in.
    readonly property int animFast:    150
    readonly property int animNormal:  250
    readonly property int animMorph:   420   // island grow (with overshoot)
    readonly property int animShrink:  300
}
