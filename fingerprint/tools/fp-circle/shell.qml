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
            // GF_SENSOR_CX / GF_SENSOR_CY (panel px) override the centre, for experiments
            readonly property real cx: (parseInt(Quickshell.env("GF_SENSOR_CX")) || 625) / 2
            readonly property real cy: (parseInt(Quickshell.env("GF_SENSOR_CY")) || 1915) / 2
            x: cx - r
            y: cy - r
            width: 2 * r
            height: 2 * r
            radius: r
            color: "white"
        }
    }
}
