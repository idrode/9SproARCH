// Bottom bar: reserves a thin strip under the windows, as Android's gesture
// navigation does, so the bottom gesture never covers an app. The pill is
// drawn by Gestures.qml (it moves with the finger). It stays with an app
// fullscreen, which ends above it.
import Quickshell
import Quickshell.Wayland
import QtQuick

PanelWindow {
    anchors { bottom: true; left: true; right: true }
    implicitHeight: Theme.navHeight
    // with the dock pinned (Dock.qml) it also reserves the dock's room, so
    // the windows end above the dock and the dock sits right on this bar
    exclusiveZone: Theme.navHeight + Math.round((Theme.dockHeight + Theme.dockMargin) * Status.dockZoneP)
    color: Theme.bg
    WlrLayershell.namespace: "nx769j-navbar"
    TouchLog { name: "nx769j-navbar" }   // press log (TouchLog.qml)
    Rectangle { visible: Theme.neo; width: parent.width; height: 3; color: Theme.ink }
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
}
