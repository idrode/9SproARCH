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
    readonly property color bg: dark ? Theme.pick("#242827", Theme.ink) : Theme.neo ? Theme.qsAction : Theme.qsWhite
    readonly property color ink: dark ? "#ffffff" : Theme.qsWhiteInk
    signal tapped()

    width: size; height: size
    radius: Theme.r(size / 2)
    color: !tap.pressed || Theme.neo ? bg : dark ? Qt.lighter(bg, 1.35) : Theme.qsWhitePress
    border { width: Theme.line(0); color: Theme.ink }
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
