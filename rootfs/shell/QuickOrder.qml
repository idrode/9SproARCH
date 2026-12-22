pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

// The order of the quick settings' buttons (QuickPanel.qml), changed by
// dragging them and kept in ~/.local/state/nx769j-quick.json. One list for
// all the rows: the first `top` go under the clock, the next `main` are stage
// 1, the rest come below. The power buttons are apart, always last.
Singleton {
    id: root
    readonly property int top: 1
    readonly property int main: 8
    readonly property var defaults: ["hypr",
        "usb", "wifi", "cell", "tailscale", "torch", "bt", "translate", "rotation",
        "alarm", "record", "mic", "qr", "awake"]
    property var ids: defaults

    function move(from, to) {
        if (from === to || from < 0 || to < 0) return
        const l = ids.slice()
        l.splice(to, 0, l.splice(from, 1)[0])
        ids = l
        store.setText(JSON.stringify(l) + "\n")
    }
    FileView {
        id: store
        path: Quickshell.env("HOME") + "/.local/state/nx769j-quick.json"
        printErrors: false
        onLoaded: {
            try {
                const l = JSON.parse(text())
                if (!Array.isArray(l)) return
                // buttons that no longer exist go; new ones come last
                const known = l.filter((id, i) => root.defaults.includes(id) && l.indexOf(id) === i)
                root.ids = known.concat(root.defaults.filter(id => !known.includes(id)))
            } catch (err) {}
        }
    }
}
