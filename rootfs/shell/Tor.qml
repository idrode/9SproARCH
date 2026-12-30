pragma Singleton
// The quick settings' Tor button: Android's Firefox and Android's DNS through
// Tor, while nx769j-tor.service runs (rust/nx769j-tor, rootfs/tor/setup.sh). It is
// off after a boot. The service says how it goes in /run/nx769j-tor/state:
// "waiting" (for Droidloom), "connecting 45", "on" or "error ..."; no file = off.
// qs ipc call tor set true|false | get
import Quickshell
import Quickshell.Io
import QtQuick

Singleton {
    id: root
    property bool available: false
    property string state: ""
    property bool wanted: false             // tapped, the service has not answered yet
    readonly property bool on: state === "on"
    readonly property bool failed: state.startsWith("error")
    readonly property bool connecting: wanted || state === "waiting" || state.startsWith("connecting")
    property string _told: ""

    function set(v) {
        if (ctl.running) return
        wanted = v
        if (!v) state = ""
        ctl.command = ["systemctl", "--no-ask-password", v ? "start" : "stop", "nx769j-tor.service"]
        ctl.running = true
    }
    function toggle() { set(!(on || connecting || failed)) }
    function refresh() { probe.running = true; if (!ctl.running) file.reload() }
    function _read(s) {
        state = s
        if (s !== "") wanted = false
        if (failed && _told !== s) Quickshell.execDetached(["notify-send", "-a", "Tor", "Tor", s.slice(6)])
        _told = failed ? s : ""
    }

    Process {
        id: ctl
        stderr: StdioCollector { onStreamFinished: if (text.trim() !== "") console.warn("tor:", text.trim()) }
        onExited: code => { if (code !== 0) root.wanted = false; file.reload() }
    }
    Process {
        id: probe
        running: true
        command: ["test", "-e", "/etc/systemd/system/nx769j-tor.service"]
        onExited: code => root.available = code === 0
    }
    FileView {
        id: file
        path: "/run/nx769j-tor/state"
        printErrors: false
        onLoaded: if (!ctl.running) root._read(text().trim())
        onLoadFailed: if (!ctl.running) root._read("")
    }
    // while it matters: closely until it is connected, then now and then
    Timer {
        interval: root.connecting ? 700 : 5000
        repeat: true
        running: root.connecting || root.on || root.failed
        onTriggered: file.reload()
    }
    IpcHandler {
        target: "tor"
        function set(on: bool) { root.set(on) }
        function get(): string { return root.state || (root.wanted ? "starting" : "off") }
    }
}
