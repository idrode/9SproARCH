// sudo asks for the finger (nx769j-fp-pam): the command, the mark over the sensor and a
// button for the password. With a finger on it, black and the white disc that lights the
// sensor. It decides nothing: it only says `lit` and `cancel`.
import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Io

ShellRoot {
    PanelWindow {
        id: win
        property var disc: [558, 1858, 94]      // panel pixels
        property bool lit: false
        property string note: ""
        readonly property real cx: disc[0] / 2
        readonly property real cy: disc[1] / 2
        readonly property real rad: disc[2] / 2

        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "nx769j-fp-ask"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        color: lit ? "black" : "#f2000000"

        Socket {
            id: helper
            path: Quickshell.env("NX769J_ASK_SOCKET")
            connected: true
            parser: SplitParser {
                onRead: line => {
                    const w = line.trim().split(" ");
                    if (w[0] === "ready") {
                        const v = w.slice(1).map(Number);
                        if (v.length === 3 && !v.some(isNaN)) win.disc = v;
                    } else if (w[0] === "down") {
                        frames.n = 0;
                        win.lit = true;
                    } else if (w[0] === "dark") {
                        win.lit = false;
                    } else if (w[0] === "nomatch") {
                        win.note = "Huella no reconocida";
                    } else if (w[0] === "bad") {
                        win.note = "Apoya la yema entera sobre la marca";
                    }
                }
            }
        }
        // The disc is really on the screen after a few frames.
        FrameAnimation {
            id: frames
            property int n: 0
            running: win.lit && n < 3
            onTriggered: if (++n === 3) { helper.write("lit\n"); helper.flush() }
        }

        Column {
            visible: !win.lit
            anchors.horizontalCenter: parent.horizontalCenter
            y: 250
            width: parent.width - 72
            spacing: 18
            Text { width: parent.width; horizontalAlignment: Text.AlignHCenter
                   text: "Permiso de administrador"
                   color: "white"; font.pixelSize: 28; font.weight: Font.DemiBold }
            Rectangle {
                width: parent.width; height: cmd.implicitHeight + 32; radius: 18; color: "#1cffffff"
                Text { id: cmd
                       anchors { left: parent.left; right: parent.right; margins: 16; verticalCenter: parent.verticalCenter }
                       text: Quickshell.env("NX769J_ASK_COMMAND") || "sudo"
                       textFormat: Text.PlainText; wrapMode: Text.WrapAnywhere
                       horizontalAlignment: Text.AlignHCenter
                       color: "#00ffb7"; font.family: "CaskaydiaCove NF"; font.pixelSize: 18 }
            }
            Text { width: parent.width; horizontalAlignment: Text.AlignHCenter
                   text: win.note || "Apoya el dedo en la marca para confirmar"
                   color: win.note ? "#ff6b6b" : "#b3ffffff"; font.pixelSize: 17; wrapMode: Text.WordWrap }
        }
        Text {
            visible: !win.lit
            x: win.cx - width / 2; y: win.cy - height / 2
            text: "fingerprint"; font.family: "Material Symbols Rounded"; font.pixelSize: 84; color: "#00ffb7"
        }
        Rectangle {
            visible: win.lit
            x: win.cx - win.rad; y: win.cy - win.rad
            width: 2 * win.rad; height: width; radius: win.rad; color: "white"
        }
        Rectangle {
            visible: !win.lit
            anchors.horizontalCenter: parent.horizontalCenter
            y: 1090; width: 230; height: 56; radius: 28
            color: area.pressed ? "#00ffb7" : "#26ffffff"
            Text { anchors.centerIn: parent; text: "Usar contraseña"; font.pixelSize: 17
                   color: area.pressed ? "black" : "white" }
            MouseArea { id: area; anchors.fill: parent; onClicked: { helper.write("cancel\n"); helper.flush() } }
        }
    }
}
