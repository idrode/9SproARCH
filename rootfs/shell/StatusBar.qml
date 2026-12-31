// Android-style status bar, in two pills (BarPill.qml): clock on the left; Bluetooth, wifi, mobile
// network and battery on the right. Reserves its height so windows start
// below it, and stays when an app goes fullscreen. Text, Bluetooth and the
// charging bolt in kitty's font (CaskaydiaCove Nerd Font); wifi, signal and
// battery are drawn (WifiIcon, CellIcon, BatteryGlyph).
// The island (Island.qml) rests as a circle right of the clock; a pull down on its right
// part opens the quick settings (QuickPanel.qml).
import Quickshell
import Quickshell.Wayland
import QtQuick

PanelWindow {
    id: bar

    anchors { top: true; left: true; right: true }
    implicitHeight: Theme.barHeight
    // Status.barHidden (two fingers up twice): gone, windows take its room
    // animated with the island (Status.barZoneP): the window follows it
    exclusiveZone: Math.round(Theme.barHeight * Status.barZoneP)
    // stays mapped while its contents fade out with the island
    visible: !Status.barHidden || Status.barFade > 0 || Status.barZoneP > 0
    color: "transparent"     // just the pills over the wallpaper / apps
    WlrLayershell.namespace: "nx769j-statusbar"
    TouchLog { name: "nx769j-statusbar" }   // press log (TouchLog.qml)

    // The quick settings cover the bar with their blurred picture of the
    // screen, so it goes only once they are down: gone any earlier it was
    // missing for a frame or two before that picture appeared.
    readonly property real contentOpacity: Status.quickPanel >= 1 ? 0 : Status.barFade

    Rectangle {     // neo: a solid strip with a black line under it
        visible: Theme.neo
        opacity: bar.contentOpacity
        anchors.fill: parent
        color: Theme.barBack
        Rectangle { anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                    height: 3; color: Theme.ink }
    }

    // The clock. Pulled down or tapped, the calendar comes out of it: that is
    // ClockCard.qml, over it in the island's window, which hides this one.
    BarPill {
        id: left
        opacity: Theme.clockOpen ? 0 : bar.contentOpacity
        x: Theme.clockX
        anchors { verticalCenter: parent.verticalCenter; verticalCenterOffset: Theme.barTop / 2 }
        ClockRow { anchors.verticalCenter: parent.verticalCenter }
    }
    // no nearer to the sides than the windows: gaps_out + gaps_in from the edge (scrolling layout)
    Binding { target: Theme; property: "barEdge"; value: HyprSettings.num("general.gaps_out", Theme.pick(6, 10)) + HyprSettings.num("general.gaps_in", Theme.pick(7, 10)) }
    Binding { target: Theme; property: "clockW"; value: left.width }
    // The three together are in the middle of the screen. The island grows to
    // both sides of a point that depends only on the other two, and each of
    // them keeps its distance to the end on its side (as drawn, so they move
    // as one), up to the edge of the screen.
    Binding { target: Theme; property: "clockX"; value: Math.max(Theme.barEdge, Theme.islandStart - Theme.barGap - left.width) }
    Binding { target: Theme; property: "islandMid"; value: (bar.width + left.goal - icons.goal) / 2 }
    Binding { target: Theme; property: "islandRoom"; value: bar.width - 2 * (Theme.barEdge + Theme.barGap) - left.goal - icons.goal }

    // The icons, on the other side of the island: they go with its right end as it stretches
    // and moves, up to the edge of the screen.
    BarPill {
        id: icons
        atRight: true
        opacity: bar.contentOpacity
        x: Math.min(Theme.islandEnd + Theme.barGap, bar.width - Theme.barEdge - width)
        anchors { verticalCenter: parent.verticalCenter; verticalCenterOffset: Theme.barTop / 2 }
        BarIcons { anchors.verticalCenter: parent.verticalCenter }
    }
    Binding { target: Theme; property: "barIconsX"; value: icons.x }
}
