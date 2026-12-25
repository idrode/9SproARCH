pragma Singleton
// "Carga hasta el 80 %", from the quick settings: while `on`, the battery is
// charged up to 80 % and again from 75 % (the kernel's charge thresholds,
// which nothing keeps across a reboot: they are written again at start).
// Off = up to 100 %. Written by the video group (95-nx769j-charge-limit.rules).
// Kept in ~/.local/state/nx769j-charge-limit.
// qs ipc call chargelimit set true|false | get | read
import Quickshell
import Quickshell.Io
import QtQuick

Singleton {
    id: root

    property bool on: false
    property string applied: ""     // "start/end", as the kernel reads it back
    property bool _loaded: false
    readonly property string _want: on ? "75/80" : "95/100"

    function set(value) {
        if (on === value) return
        on = value
        store.setText(value ? "on\n" : "off\n")
        apply()
    }
    function apply() {
        if (writer.running) { again.restart(); return }
        // never asked for: leave the kernel's default alone
        if (!on && applied === "" && !store.text().trim()) return
        const p = _want.split("/")
        // end first: the kernel moves the start with it
        writer.command = ["sh", "-c",
            'cd /sys/class/power_supply/qcom-battmgr-bat || exit 1; '
            + 's=charge_control_start_threshold e=charge_control_end_threshold; '
            + '[ "$(cat $s)/$(cat $e)" = "$1/$2" ] || { echo "$2" > $e && echo "$1" > $s; }; '
            + 'echo "$(cat $s)/$(cat $e)"', "sh", p[0], p[1]]
        writer.running = true
    }

    Process {
        id: writer
        stdout: StdioCollector { onStreamFinished: root.applied = text.trim() }
        onExited: if (root.applied !== root._want) retry.start(); else retry.stop()
    }
    Timer { id: again; interval: 300; onTriggered: root.apply() }
    Timer { id: retry; interval: 15000; onTriggered: root.apply() }

    // plugged in: the ADSP may have restarted and forgotten it
    readonly property bool charging: Status.charging
    onChargingChanged: if (_loaded && charging) apply()

    FileView {
        id: store
        path: Quickshell.env("HOME") + "/.local/state/nx769j-charge-limit"
        printErrors: false
        onLoaded: {
            if (root._loaded) return
            root._loaded = true
            root.on = text().trim() === "on"
            root.apply()
        }
        onLoadFailed: root._loaded = true
    }

    IpcHandler {
        target: "chargelimit"
        function set(value: bool) { root.set(value) }
        function get(): bool { return root.on }
        function read(): string { return root.applied }
    }
}
