pragma Singleton

// Seconds without a touch until the phone locks and its screen goes off
// (5 s later; it dims 10 s before). scripts/nx769j-idle keeps the choice in
// ~/.local/state/nx769j-screen-timeout and starts hypridle again with it.
// qs ipc call screentimeout set <seconds> | get
import Quickshell
import Quickshell.Io
import QtQuick

Singleton {
    id: root
    property int seconds: 60
    property int _next: 0           // chosen while the script was still at work

    function set(s) {
        if (s === seconds) return
        seconds = s
        if (setter.running) { _next = s; return }
        run(s)
    }
    function run(s) {
        _next = 0
        setter.command = [Quickshell.shellPath("scripts/nx769j-idle"), String(s)]
        setter.running = true
    }
    Process {
        id: setter
        stderr: StdioCollector { onStreamFinished: if (text.trim() !== "") console.warn(text.trim()) }
        onExited: code => {
            if (root._next > 0) root.run(root._next)
            else if (code !== 0) store.reload()
        }
    }
    FileView {
        id: store
        path: Quickshell.env("HOME") + "/.local/state/nx769j-screen-timeout"
        printErrors: false
        onLoaded: { const s = parseInt(text()); if (s > 0) root.seconds = s }
    }
    IpcHandler {
        target: "screentimeout"
        function set(seconds: int) { root.set(seconds) }
        function get(): int { return root.seconds }
    }
}
