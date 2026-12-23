// The light for the under-display sensor, as ZTE's FingerprintSensorUi draws it: a plain
// white disc over the sensor and black everywhere else (so that no other light gets in).
// Position in panel pixels: /run/gf-disc ("cx cy r") if it exists, else GF_SENSOR_CX /
// GF_SENSOR_CY / GF_DISC_PX, else the stock values.
import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Io

ShellRoot {
    PanelWindow {
        id: win
        property string statusText: ""
        property var disc: [parseInt(Quickshell.env("GF_SENSOR_CX")) || 558,
                            parseInt(Quickshell.env("GF_SENSOR_CY")) || 1858,
                            parseInt(Quickshell.env("GF_DISC_PX")) || 94]
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "nx769j-fp-circle"
        color: "black"
        mask: Region {}

        FileView {
            path: Quickshell.env("GF_STATUS_FILE") || "/run/gf-status"
            watchChanges: true
            printErrors: false
            onFileChanged: reload()
            onLoaded: win.statusText = text()
        }
        FileView {
            id: pos
            path: Quickshell.env("GF_DISC_FILE") || "/run/gf-disc"
            watchChanges: true
            printErrors: false
            onFileChanged: reload()
            onLoaded: {
                const v = text().trim().split(/\s+/).map(Number);
                if (v.length === 3 && !v.some(isNaN)) win.disc = v;
            }
        }
        Column {
            readonly property var ln: win.statusText.split("\n")
            visible: ln.length >= 3
            anchors.horizontalCenter: parent.horizontalCenter
            y: 330
            spacing: 14
            Text { anchors.horizontalCenter: parent.horizontalCenter; text: parent.ln[0] || ""
                   color: "#888888"; font.pixelSize: 56; font.bold: true }
            Text { anchors.horizontalCenter: parent.horizontalCenter; text: parent.ln[1] || ""
                   color: "#00806a"; font.pixelSize: 26 }
            Text { anchors.horizontalCenter: parent.horizontalCenter; text: parent.ln[2] || ""
                   color: "#777777"; font.pixelSize: 22 }
        }
        Rectangle {
            readonly property real r: win.disc[2] / 2
            x: win.disc[0] / 2 - r
            y: win.disc[1] / 2 - r
            width: 2 * r; height: 2 * r; radius: r
            color: "white"
        }
    }
}
