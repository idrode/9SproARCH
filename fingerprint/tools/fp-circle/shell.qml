// White disc over the under-display fingerprint sensor (optical sensor needs
// light). Sensor centre (558,1858) r=94 in panel pixels = (279,929) r=47 at
// scale 2. Touch passes through (empty input mask).
import QtQuick
import Quickshell
import Quickshell.Wayland

ShellRoot {
    PanelWindow {
        id: win
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "nx769j-fp-circle"
        color: "transparent"
        mask: Region {}

        Rectangle {
            readonly property real r: 47   // match the sensor (r=47 logical)
            x: 279 - r
            y: 929 - r
            width: 2 * r
            height: 2 * r
            radius: r
            color: "white"
        }
    }
}
