// A round button of the quick settings' last row (QuickPanel.qml), or
// with a width of its own a bar as round at the ends: fastfetch's bar, the
// profile picture, Hyprland and power. White, or dark with white on it; what
// it shows goes inside it.
import QtQuick

Rectangle {
    id: rb
    property int size: 60
    property bool ready: true       // takes taps
    property bool dark: false
    property bool square: false     // square corners ("tarjeta" theme)
    readonly property color bg: Theme.mango ? Theme.slab : Theme.glass ? "#e6000000" : dark ? Theme.pick("#242827", Theme.ink) : Theme.neo ? Theme.qsAction : Theme.qsWhite
    readonly property color ink: Theme.glass ? Theme.tone("#ffffff") : dark ? "#ffffff" : Theme.qsWhiteInk
    signal tapped()

    width: size; height: size
    radius: Theme.r(square ? 10 : size / 2)
    color: !tap.pressed || Theme.neo ? bg : Theme.glass ? Theme.hue("#2a2a2c", "#47ffffff") : dark ? Qt.lighter(bg, 1.35) : Theme.qsWhitePress
    border { width: Theme.mango ? 1 : Theme.glass ? 0 : Theme.line(0); color: Theme.hue(Theme.hair, Theme.ink) }
    GlassEdge { sunken: tap.pressed; drop: 4; shadow: "#000000" }
    scale: tap.pressed ? 1 + 3.6 / width : 1
    Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
    HardShadow { off: 5 }
    MouseArea {
        id: tap
        anchors.fill: parent
        enabled: rb.ready
        onClicked: rb.tapped()
    }
}
