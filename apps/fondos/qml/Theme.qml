pragma Singleton
import QtQuick

// The phone shell's "negro" theme (rootfs/shell/Theme.qml): OLED black,
// mint accent, Roboto, rounded icons. Sizes in logical px (558 x 1240).
QtObject {
    readonly property color bg:        "#000000"
    readonly property color card:      "#1c1c1e"
    readonly property color cardPress: "#2c2c30"
    readonly property color field:     "#1c1c1e"
    readonly property color line:      "#2a2a2e"
    readonly property color fg:        "#ffffff"
    readonly property color fgDim:     "#a0a0a0"
    readonly property color fgFaint:   "#666666"
    readonly property color accent:    "#00ffb7"      // the island's mint
    readonly property color accentInk: "#000000"
    readonly property color danger:    "#ff6b6b"
    readonly property string font:     "Roboto"
    readonly property string icons:    "Material Symbols Rounded"
    readonly property int radius:      20
}
