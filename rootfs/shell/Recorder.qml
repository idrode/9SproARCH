pragma Singleton
// Screen recording, from the quick settings' "Grabar" button: choose() lets
// the finger draw the area (RecordArea.qml), which starts it; stop() ends it.
// scripts/nx769j-record does the work and outlives a reload of the shell; its
// state file says if it is running. The zoom with two fingers while it lasts
// is in the Hyprland plugin (PhoneTouch.cpp, hyprctl reclens).
// The fingers can be drawn in the video (`touches`, a switch in RecordArea.qml;
// the plugin does it, hyprctl touchshow).
// qs ipc call record touches true|false
// qs ipc call record start X Y W H | stop | choose | state
import Quickshell
import Quickshell.Io
import QtQuick

Singleton {
    id: root

    property bool active: false        // recording
    property bool choosing: false      // the finger is drawing the area
    property string geometry: ""
    property bool touches: true        // the video shows the fingers
    function setTouches(on) { touches = on; kept.setText(on ? "on\n" : "off\n") }
    FileView {
        id: kept
        path: Quickshell.env("HOME") + "/.local/state/nx769j-record-touches"
        printErrors: false
        onLoaded: root.touches = text().trim() !== "off"
    }
    readonly property string script: Quickshell.shellPath("scripts/nx769j-record")

    function choose() { if (!active) choosing = true }
    function begin(x, y, w, h) {
        if (active || startLater.running) return
        geometry = Math.round(x) + "," + Math.round(y) + " " + Math.round(w) + "x" + Math.round(h)
        choosing = false
        startLater.restart()
    }
    function stop() { Quickshell.execDetached([script, "stop"]) }
    // the area chooser must be off the screen first
    Timer { id: startLater; interval: 400
            onTriggered: Quickshell.execDetached([root.script, "start", root.geometry, root.touches ? "touches" : ""]) }

    onActiveChanged: Status.refreshRotation()     // the script locks it meanwhile

    FileView {
        id: state
        path: Quickshell.env("XDG_RUNTIME_DIR") + "/nx769j-recording"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.active = text().trim() !== ""
        // it must exist to be watched
        onLoadFailed: setText("\n")
    }

    IpcHandler {
        target: "record"
        function choose() { root.choose() }
        function start(x: int, y: int, w: int, h: int) { root.begin(x, y, w, h) }
        function stop() { root.stop() }
        function touches(on: bool) { root.setTouches(on) }
        function state(): string { return "active " + root.active + " choosing " + root.choosing }
    }
}
