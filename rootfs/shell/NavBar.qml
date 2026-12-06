// Bottom bar: reserves a thin strip under the windows, as Android's gesture
// navigation does, so the bottom gesture never covers an app. The pill is
// drawn by Gestures.qml (it moves with the finger).
import Quickshell
import Quickshell.Wayland
import QtQuick

PanelWindow {
    anchors { bottom: true; left: true; right: true }
    implicitHeight: Theme.navHeight
    exclusiveZone: Theme.navHeight
    color: Theme.bg
    WlrLayershell.namespace: "nx769j-navbar"
    visible: !Theme.appFullscreen
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
}
