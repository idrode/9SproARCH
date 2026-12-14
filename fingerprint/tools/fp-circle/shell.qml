// White disc over the under-display fingerprint sensor (optical sensor needs
// light). Sensor centre (558,1858) r=94 in panel pixels = (279,929) r=47 at
// scale 2. Touch passes through (empty input mask).
import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Io

ShellRoot {
    PanelWindow {
        id: win
        property string statusText: ""
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "nx769j-fp-circle"
        color: "transparent"
        mask: Region {}

        // Progress for the person pressing: /run/gf-status = 3 lines (remaining, last press, hint)
        FileView {
            id: st
            path: "/run/gf-status"
            watchChanges: true
            onFileChanged: reload()
            onLoaded: win.statusText = text()
        }
        Column {
            readonly property var ln: win.statusText.split("\n")
            visible: ln.length >= 3
            anchors.horizontalCenter: parent.horizontalCenter
            y: 330
            spacing: 14
            Text { anchors.horizontalCenter: parent.horizontalCenter; text: parent.ln[0] || ""
                   color: "white"; font.pixelSize: 56; font.bold: true }
            Text { anchors.horizontalCenter: parent.horizontalCenter; text: parent.ln[1] || ""
                   color: "#00ffb7"; font.pixelSize: 26 }
            Text { anchors.horizontalCenter: parent.horizontalCenter; text: "Ahora: " + (parent.ln[2] || "")
                   color: "#bbbbbb"; font.pixelSize: 22 }
        }

        Rectangle {
            readonly property real r: parseInt(Quickshell.env("GF_DISC_R")) || 47   // logical px; sensor icon is r=47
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
