// Android-style status bar: clock on the left; Bluetooth, wifi, mobile
// network and battery on the right. Reserves its height so windows start
// below it, and stays when an app goes fullscreen. Text, Bluetooth and the
// charging bolt in kitty's font (CaskaydiaCove Nerd Font); wifi, signal and
// battery are drawn (WifiIcon, CellIcon, BatteryGlyph).
// The island (Island.qml) sits over its centre; a pull down on its right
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
    color: "transparent"     // just the text over the wallpaper / apps
    WlrLayershell.namespace: "nx769j-statusbar"
    TouchLog { name: "nx769j-statusbar" }   // press log (TouchLog.qml)

    // The quick settings cover the bar with their blurred picture of the
    // screen, so it goes only once they are down: gone any earlier it was
    // missing for a frame or two before that picture appeared.
    readonly property real contentOpacity: Status.quickPanel >= 1 ? 0
        : (1 - Math.min(1, Status.appDrawer / 0.4)) * Status.barFade

    Rectangle {     // neo: a solid strip with a black line under it
        visible: Theme.neo
        opacity: bar.contentOpacity
        anchors.fill: parent
        color: Theme.barBack
        Rectangle { anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                    height: 3; color: Theme.ink }
    }

    BarText {
        id: clock
        opacity: bar.contentOpacity
        anchors { left: parent.left; leftMargin: Theme.barPad
                  verticalCenter: parent.verticalCenter; verticalCenterOffset: Theme.barTop / 2 }
        text: Qt.formatDateTime(Status.now, "HH:mm")
    }

    BarGlyph {
        opacity: bar.contentOpacity
        visible: KeepAwake.on                               // quick settings: the screen never turns off alone
        anchors { left: clock.right; leftMargin: 6; verticalCenter: clock.verticalCenter }
        text: "\u{F0176}"                                   // coffee
    }

    BarIcons {
        opacity: bar.contentOpacity
        anchors { right: parent.right; rightMargin: Theme.barPad
                  verticalCenter: parent.verticalCenter; verticalCenterOffset: Theme.barTop / 2 }
    }
}
