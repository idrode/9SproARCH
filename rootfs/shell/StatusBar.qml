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
    implicitHeight: Theme.barHeight + (Theme.side ? 8 : 0)       // and their shadow
    // Status.barHidden (two fingers up twice): gone, windows take its room
    // animated with the island (Status.barZoneP): the window follows it
    exclusiveZone: Theme.side ? 0 : Math.round(Theme.barHeight * Status.barZoneP)
    exclusionMode: Theme.side ? ExclusionMode.Ignore : ExclusionMode.Normal
    // noctara: over the apps, which reach the top, and over the drawer. Only the arrow takes touches
    WlrLayershell.layer: Theme.side ? WlrLayer.Overlay : WlrLayer.Top
    mask: Region { item: Theme.side ? arrowZone : everything }
    Item { id: everything; anchors.fill: parent }
    // stays mapped while its contents fade out with the island
    visible: !Status.barHidden || Status.barFade > 0 || Status.barZoneP > 0
    color: "transparent"     // just the pills over the wallpaper / apps
    WlrLayershell.namespace: "nx769j-statusbar"
    TouchLog { name: "nx769j-statusbar" }   // press log (TouchLog.qml)

    // The quick settings cover the bar with their blurred picture of the
    // screen, so it goes only once they are down: gone any earlier it was
    // missing for a frame or two before that picture appeared.
    readonly property real contentOpacity: Status.quickPanel >= 1 ? 0 : Status.barFade

    // "noctara": just the arrow that unfolds the bar (SideBar.qml) and, with
    // that folded, the time and the icons on the right, as they are in it
    Item {
        visible: Theme.side
        opacity: Theme.islandCard && !Theme.clockBeside ? 0 : bar.contentOpacity       // the island's card is over it
        width: parent.width; height: Theme.barHeight
        Rectangle {
            width: Theme.sideWidth; height: parent.height
            HardShadow { off: 4; height: parent.height - 4 * Theme.sideK }      // unfolded, the bar goes on under it
            color: arrowTap.pressed ? Theme.sCard : Theme.sSurface
            Rectangle { anchors { right: parent.right; top: parent.top; bottom: parent.bottom } width: 1; color: Theme.sLine }
            Rectangle { anchors { left: parent.left; right: parent.right; bottom: parent.bottom } height: 1; color: Theme.sLine; opacity: 1 - Theme.sideK }
            Icon {
                anchors.centerIn: parent
                text: "chevron_right"; font.pixelSize: 26; color: Theme.sAccent
                rotation: 180 * Theme.sideK
            }
            Rectangle {     // as dark as the rest of the bar behind the calendar
                anchors.fill: parent; color: "#000000"; opacity: Theme.clockBeside ? 0.45 : 0
                Behavior on opacity { NumberAnimation { duration: 200 } }
            }
        }
        Item {
            id: arrowZone      // wider than what is seen: for the finger
            width: Theme.sideWidth + 24; height: parent.height
            TapHandler { id: arrowTap; enabled: Theme.side; gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: Theme.setSide(!Theme.sideOpen) }
        }
        Rectangle {
            id: sideRight
            anchors { right: parent.right; rightMargin: 4 }
            HardShadow { off: 4 }
            width: sideRow.implicitWidth + 24; height: parent.height
            color: Theme.sSurface
            opacity: 1 - Theme.sideK
            visible: opacity > 0
            Rectangle { width: 1; height: parent.height; color: Theme.sLine }
            Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.sLine }
            Row {
                id: sideRow
                anchors.centerIn: parent
                spacing: 12
                BarIcons { anchors.verticalCenter: parent.verticalCenter }
                BarText { anchors.verticalCenter: parent.verticalCenter; text: Qt.formatDateTime(Status.now, "HH:mm"); color: Theme.sAccent; font.weight: Font.Bold }
            }
        }
    }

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
        visible: !Theme.side
        opacity: Theme.clockOpen ? 0 : bar.contentOpacity
        x: Theme.clockX
        anchors { verticalCenter: parent.verticalCenter; verticalCenterOffset: Theme.barTop / 2 }
        ClockRow { anchors.verticalCenter: parent.verticalCenter }
    }
    // no nearer to the sides than the windows: gaps_out + gaps_in from the edge (scrolling layout)
    Binding { target: Theme; property: "barEdge"; value: HyprSettings.num("general.gaps_out", Theme.pick(6, 10)) + HyprSettings.num("general.gaps_in", Theme.pick(7, 10)) }
    Binding { target: Theme; property: "clockW"; value: Theme.side ? Theme.sideWidth : left.width }
    // The three together are in the middle of the screen. The island grows to
    // both sides of a point that depends only on the other two, and each of
    // them keeps its distance to the end on its side (as drawn, so they move
    // as one), up to the edge of the screen.
    Binding { target: Theme; property: "clockX"; value: Theme.side ? 0 : Math.max(Theme.barEdge, Theme.islandStart - Theme.barGap - left.width) }
    Binding { target: Theme; property: "islandMid"; value: (bar.width + left.goal - icons.goal) / 2 }
    Binding { target: Theme; property: "islandRoom"; value: bar.width - 2 * (Theme.barEdge + Theme.barGap) - left.goal - icons.goal }

    // The icons, on the other side of the island: they go with its right end as it stretches
    // and moves, up to the edge of the screen.
    BarPill {
        id: icons
        visible: !Theme.side
        atRight: true
        opacity: bar.contentOpacity
        x: Math.min(Theme.islandEnd + Theme.barGap, bar.width - Theme.barEdge - width)
        anchors { verticalCenter: parent.verticalCenter; verticalCenterOffset: Theme.barTop / 2 }
        BarIcons { anchors.verticalCenter: parent.verticalCenter }
    }
    Binding { target: Theme; property: "barIconsX"; value: Theme.side ? sideRight.x : icons.x }
}
