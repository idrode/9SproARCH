// Termux-style handles at the two ends of a kitty selection made by touch.
//
// The Hyprland plugin (PhoneTouch.cpp) does the work: a long press on kitty
// selects the word under the finger, and a finger put on a handle drags that
// end of the selection. It tells us where the ends are over socket2:
//   phonetouch>>ksel,ax,ay,bx,by   selection made / changed: start a, end b
//   phonetouch>>hgrab              a handle is being dragged (hide until done)
//   phonetouch>>kclear             selection gone (tap elsewhere, copy, paste)
// The handles only draw: they take no input (the plugin catches the touch
// before it reaches them), so this is two small click-through layers.
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import QtQuick

Scope {
    id: root
    required property var screen

    property bool shown: false
    property real ax: 0
    property real ay: 0
    property real bx: 0
    property real by: 0

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name !== "phonetouch")
                return
            const d = event.data.split(",")
            if (d[0] === "ksel" && d.length === 5) {
                root.ax = +d[1]; root.ay = +d[2]; root.bx = +d[3]; root.by = +d[4]
                root.shown = true
            } else if (d[0] === "hgrab" || d[0] === "kclear") {
                root.shown = false
            }
        }
    }
    // the app changed: the handles belonged to the other one
    readonly property var active: ToplevelManager.activeToplevel
    onActiveChanged: shown = false

    component Handle: PanelWindow {
        id: h
        required property bool start      // start handle: its tip points up-right
        required property real tipX
        required property real tipY
        screen: root.screen
        anchors { top: true; left: true }
        // the tip (the square corner) touches the end of the selection, a bit
        // under the finger's line
        margins.left: start ? tipX - size : tipX
        margins.top: tipY + 6
        readonly property int size: 24
        implicitWidth: size
        implicitHeight: size
        visible: root.shown
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        mask: Region {}
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "nx769j-selection-handle"
        TouchLog { name: "nx769j-selection-handle" }   // press log (TouchLog.qml)
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

        // a drop: round, with the corner next to the text square
        Rectangle {
            anchors.fill: parent
            radius: Theme.r(width / 2)
            color: Theme.pick(Theme.tileOn, Theme.neoOrange)
            Rectangle {
                width: parent.width / 2
                height: parent.height / 2
                color: parent.color
                anchors.top: parent.top
                anchors.right: h.start ? parent.right : undefined
                anchors.left: h.start ? undefined : parent.left
            }
        }
    }

    Handle { start: true;  tipX: root.ax; tipY: root.ay }
    Handle { start: false; tipX: root.bx; tipY: root.by }
}
