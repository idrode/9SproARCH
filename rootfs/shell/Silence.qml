pragma Singleton
// The side (game mode) switch silences the phone: calls and notifications
// still show, without sound. Alarms, music and video keep sounding.
// - nx769j-switch (Rust) prints "on" / "off" at start and when it moves.
// - Linux side: Notifs.qml does not play the ringtone while `on`.
// - Android side (Droidloom apps play their own sounds): its ringer mode,
//   SILENT or NORMAL, over adb. It mutes ring and notification, not media
//   nor alarms. Retried until Android is up.
// - `moved` changes when the switch is moved by hand: the island shows the
//   bell for a moment (Island.qml); the bar shows it while on (BarIcons.qml).
// Test without the switch: qs ipc call silence set true|false | get
import Quickshell
import Quickshell.Io
import QtQuick

Singleton {
    id: root

    // the switch position that silences: false if it feels upside down
    readonly property bool silentWhen: true

    property bool on: false
    property int moved: 0
    property bool _known: false     // the first position is not a move

    function apply(value) {
        const was = on, first = !_known
        _known = true
        on = value
        if (first || was !== value) androidSet.start()
        if (!first && was !== value) moved++
    }

    Process {
        id: reader
        running: true
        command: ["nx769j-switch"]
        stdout: SplitParser {
            onRead: line => {
                const p = line.trim()
                if (p === "on" || p === "off") root.apply((p === "on") === root.silentWhen)
            }
        }
        stderr: SplitParser { onRead: line => console.warn(line) }
        onExited: restart.start()
    }
    Timer { id: restart; interval: 30000; onTriggered: reader.running = true }

    // Android's ringer. One adb at a time: a change meanwhile is sent after.
    property string _sent: ""
    readonly property string _wanted: on ? "SILENT" : "NORMAL"
    Process {
        id: adb
        onExited: code => {
            if (code !== 0) { root._sent = ""; androidRetry.start() }
            else if (root._sent !== root._wanted) androidSet.start()
        }
    }
    Timer {
        id: androidSet
        interval: 200
        onTriggered: {
            if (adb.running) return         // onExited sends the new one
            androidRetry.stop()
            root._sent = root._wanted
            adb.command = ["timeout", "10", "adb", "-s", Quickshell.env("NX769J_ADB") || "10.177.0.2:5555",
                           "shell", "cmd", "audio", "set-ringer-mode", root._sent]
            adb.running = true
        }
    }
    Timer { id: androidRetry; interval: 20000; onTriggered: androidSet.start() }

    IpcHandler {
        target: "silence"
        function set(value: bool) { root.apply(value) }
        function get(): bool { return root.on }
    }
}
