// The bottom edge. It draws nothing and, by itself, keeps no room: the apps reach
// the bottom of the screen and only the pill of Gestures.qml is seen over them,
// whose zone (Theme.navHeight) still takes the gestures there. With the dock
// pinned (Dock.qml) this reserves its room, so the windows end above it.
// Always mapped: mapped later, its room would go over the keyboard's.
import Quickshell
import Quickshell.Wayland
import QtQuick

PanelWindow {
    anchors { bottom: true; left: true; right: true }
    implicitHeight: 1
    exclusiveZone: Theme.dockRoom
    color: "transparent"
    mask: Region {}
    WlrLayershell.namespace: "nx769j-navbar"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
}
