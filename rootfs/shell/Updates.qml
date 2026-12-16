pragma Singleton
// The packages `pacman -Syu` would update, for the island's notices
// (NotifPage.qml). nx769j-updates does the work and leaves the result in
// ~/.local/state/nx769j-updates.json; here it is asked for 2 min after the
// start and when 12 h have gone by since the last time, on Wi-Fi only.
// A new list shows the banner once (the same list is not announced twice,
// nor is there more than one banner a day); a tap on it opens the island.
// qs ipc call updates check | count
import Quickshell
import Quickshell.Io
import QtQuick

Singleton {
    id: root

    property var packages: []       // [{ name, old, new, note }]
    property real checked: 0        // unix time of the last good look, 0 = never
    property string error: ""
    readonly property int count: packages.length
    readonly property bool checking: look.running
    signal asked()                  // the banner was tapped: show the list

    readonly property string stateDir: Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state"
    readonly property string bin: Quickshell.env("HOME") + "/.local/bin/nx769j-updates"

    function check(any) {
        if (look.running) return
        look.command = any ? [bin, "check", "--any"] : [bin, "check"]
        look.running = true
    }
    function install() { Quickshell.execDetached([bin + "-window"]) }

    function title(n) { return n === 1 ? "1 paquete por actualizar" : n + " paquetes por actualizar" }

    Process {
        id: look
        onExited: (code, status) => {
            result.reload()
            if (code === 1 || code > 4) root.error = "No se pudo comprobar"
        }
    }
    FileView {
        id: result
        path: root.stateDir + "/nx769j-updates.json"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            let d
            try { d = JSON.parse(text()) } catch (e) { return }
            root.packages = d.packages || []
            root.checked = d.checked || 0
            root.error = d.error || ""
            root.announce()
        }
    }

    // what the last banner was about: its time, then "name new" lines
    FileView { id: told; path: root.stateDir + "/nx769j-updates-told"; blockLoading: true }
    function announce() {
        if (count === 0) return
        const old = (told.text() || "").split("\n")
        const now = Date.now() / 1000
        const fresh = packages.filter(p => old.indexOf(p.name + " " + p["new"]) < 0)
        if (fresh.length === 0 || now - (parseFloat(old[0]) || 0) < 20 * 3600) return
        told.setText(Math.floor(now) + "\n" + packages.map(p => p.name + " " + p["new"]).join("\n") + "\n")
        const names = fresh.slice(0, 4).map(p => p.name).join(", ") + (fresh.length > 4 ? "…" : "")
        Quickshell.execDetached(["gdbus", "call", "--session", "--dest", "org.freedesktop.Notifications",
            "--object-path", "/org/freedesktop/Notifications", "--method", "org.freedesktop.Notifications.Notify",
            "Sistema", "0", "system-software-update", title(count), names, "[]",
            "{'x-nx769j-updates': <'1'>}", "int32 -1"])
    }

    // wall clock: the timer does not run while the phone sleeps
    Timer {
        interval: 120000; running: true; repeat: true
        onTriggered: {
            interval = 600000
            if (Date.now() / 1000 - Math.max(root.checked, root.tried) > 12 * 3600) {
                root.tried = Date.now() / 1000 - 11 * 3600      // no Wi-Fi: again in an hour
                root.check(false)
            }
        }
    }
    property real tried: 0

    IpcHandler {
        target: "updates"
        function check() { root.check(true) }
        function count(): int { return root.count }
        function open() { root.asked() }
    }
}
