pragma Singleton

// The camera's flash as a torch: every LED the kernel offers whose name says
// flash or torch (leds-qcom-flash), written through logind (brightnessctl),
// so no root. The level is kept in ~/.local/state/nx769j-torch.json; the
// torch itself always starts off.
import Quickshell
import Quickshell.Io
import QtQuick

Singleton {
    id: root
    property var leds: []               // [{ name, max }]
    readonly property bool available: leds.length > 0
    property bool on: false
    property real level: 0.5            // 0 (the dimmest) .. 1

    function set(v) { on = v; apply() }
    function setLevel(v) { level = Math.max(0, Math.min(1, v)); on = true; apply(); save.restart() }
    function refresh() { query.running = true }

    // the eye sees the low end better: squared
    function raw(max) { return on ? Math.max(1, Math.round((0.02 + 0.98 * level * level) * max)) : 0 }
    // a finger sends many values: the latest one, at most every 40 ms
    property bool _dirty: false
    function apply() { _dirty = true; if (!pace.running) { flush(); pace.start() } }
    function flush() {
        if (!_dirty) return
        _dirty = false
        for (const l of leds)
            Quickshell.execDetached(["brightnessctl", "-q", "-c", "leds", "-d", l.name, "set", String(raw(l.max))])
    }
    Timer { id: pace; interval: 40; onTriggered: if (root._dirty) { root.flush(); start() } }

    Process {
        id: query
        running: true
        command: ["brightnessctl", "-l", "-m", "-c", "leds"]    // name,class,value,percent,max
        stdout: StdioCollector {
            onStreamFinished: {
                const found = text.trim().split("\n").map(l => l.split(","))
                    .filter(f => f.length >= 5 && /flash|torch/i.test(f[0]))
                root.leds = found.map(f => ({ name: f[0], max: parseInt(f[4]) }))
                if (!pace.running) root.on = found.some(f => parseInt(f[2]) > 0)
            }
        }
    }
    Timer { id: save; interval: 600; onTriggered: store.setText(JSON.stringify({ level: root.level }) + "\n") }
    FileView {
        id: store
        path: Quickshell.env("HOME") + "/.local/state/nx769j-torch.json"
        printErrors: false
        onLoaded: { try { const v = JSON.parse(text()).level; if (v >= 0 && v <= 1) root.level = v } catch (e) {} }
    }
}
