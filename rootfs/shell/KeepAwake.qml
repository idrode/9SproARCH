pragma Singleton
// "Pantalla siempre encendida", from the quick settings: while `on`, the
// phone does not dim, lock, turn the screen off or suspend by itself (a
// systemd idle inhibitor, which hypridle respects). Only "idle", not "sleep":
// the power key still locks, and nx769j-autosleep then suspends as always.
// The state file keeps it across a reload of the shell, not across a reboot.
// qs ipc call awake set true|false | get
import Quickshell
import Quickshell.Io
import QtQuick

Singleton {
    id: root

    property bool on: false

    function set(value) {
        if (on === value) return
        on = value
        store.setText(value ? "on\n" : "\n")
    }

    Process {
        running: root.on
        command: ["systemd-inhibit", "--what=idle", "--who=Pantalla encendida",
                  "--why=Botón de los ajustes rápidos", "--mode=block", "sleep", "infinity"]
    }

    FileView {
        id: store
        path: Quickshell.env("XDG_RUNTIME_DIR") + "/nx769j-keep-awake"
        printErrors: false
        onLoaded: root.on = text().trim() === "on"
    }

    IpcHandler {
        target: "awake"
        function set(value: bool) { root.set(value) }
        function get(): bool { return root.on }
    }
}
