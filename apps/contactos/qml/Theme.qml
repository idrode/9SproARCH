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
    // avatar colours: picked from the name, always the same for one person
    readonly property var avatarColors: ["#00ffb7", "#00e5ff", "#8b9cff", "#ffb86b", "#ff8fab", "#b8f35c", "#c49bff", "#5cd6c0"]
    function avatarColor(name) {
        let h = 0
        for (let i = 0; i < name.length; i++) h = (h * 31 + name.charCodeAt(i)) >>> 0
        return avatarColors[h % avatarColors.length]
    }
}
