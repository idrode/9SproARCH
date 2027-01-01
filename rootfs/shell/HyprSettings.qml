pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

// Hyprland's options changed from the phone (SettingsPanel.qml). Only what
// differs from the config is kept, one "option = Lua value" per line, in
// ~/.local/state/nx769j-hypr.conf; nx769j.lua applies that file at the end of
// every load, so it survives reloads (rotation) and restarts. "hz" is the
// panel's refresh rate, the rest are hl.config options with dots. The looks
// (gaps, border, decoration) are kept apart for each theme (Theme.qml): the
// lines of neo and noctara begin with their name.
Singleton {
    id: root

    readonly property var options: [
        "general.layout", "scrolling.column_width",
        "general.gaps_in", "general.gaps_out", "general.border_size", "general.col.active_border", "general.col.inactive_border",
        "decoration.rounding", "decoration.active_opacity", "decoration.inactive_opacity",
        "decoration.blur.enabled", "decoration.blur.size", "decoration.blur.passes",
        "decoration.shadow.enabled", "animations.enabled",
        "plugin.scrolloverview.scale", "plugin.scrolloverview.workspace_gap", "plugin.scrolloverview.blur",
        "input.kb_layout", "input.sensitivity", "input.touchpad.natural_scroll",
    ]

    property var values: ({})        // in use now; a colour is "aarrggbb aarrggbb 45deg"
    property var overrides: ({})     // option -> Lua text
    readonly property string look: Theme.neo ? "neo." : Theme.side ? "noctara." : ""      // before its keys
    function isLook(k) { return /^(general\.(gaps|border|col)|decoration\.)/.test(k) }
    function keyOf(k) { return look !== "" && isLook(k) ? look + k : k }
    // of the theme in use: its own looks and what both share
    function mine(key) {
        const m = key.match(/^(neo|noctara)\./)
        return m ? m[0] === look : !(look !== "" && isLook(key))
    }
    readonly property bool changed: Object.keys(overrides).some(mine)
    Connections {           // the script reloads Hyprland: read it again after
        target: Theme
        function onNameChanged() { root._dirty = ({}); reread.restart() }
    }
    function num(k, d) { const v = values[k]; return typeof v === "number" ? v : d }

    // ── changing ────────────────────────────────────────────────────────
    function lua(v) {
        if (typeof v === "number") return Number.isInteger(v) ? String(v) : v.toFixed(2)
        if (typeof v === "boolean") return v ? "true" : "false"
        return JSON.stringify(v)
    }
    function set(k, v) { put(k, v, lua(v)) }
    // a border: colours as aarrggbb, at 45 degrees
    function setBorder(k, colors) {
        const rgba = colors.map(c => '"rgba(' + c.slice(2) + c.slice(0, 2) + ')"')
        put(k, colors.join(" ") + " 45deg", "{ colors = { " + rgba.join(", ") + " }, angle = 45 }")
    }
    function put(k, v, text) {
        if (values[k] === v) return
        values = Object.assign({}, values, { [k]: v })
        overrides = Object.assign({}, overrides, { [keyOf(k)]: text })
        _dirty[k] = text
        if (!apply.running) apply.start()
        save.restart()
    }
    // the refresh rate is part of the monitor rule: the config sets it
    function setHz(hz) {
        if (values.hz === hz) return
        values = Object.assign({}, values, { hz: hz })
        overrides = Object.assign({}, overrides, { hz: String(hz) })
        _reload = true
        save.restart()
    }
    function reset() {
        _dirty = ({})
        const o = {}
        for (const k in overrides) if (!mine(k)) o[k] = overrides[k]
        overrides = o
        _reload = true
        write()
    }
    function reload() { _reload = true; write() }

    // a slider moves many times a second: at most one hyprctl every 60 ms
    property var _dirty: ({})
    Timer {
        id: apply
        interval: 60
        onTriggered: {
            const code = Object.keys(root._dirty).map(k => {
                const p = k.split(".")
                return "hl.config({ " + p.join(" = { ") + " = " + root._dirty[k] + " }".repeat(p.length)  + ")"
            })
            root._dirty = ({})
            if (code.length) Quickshell.execDetached(["hyprctl", "eval", code.join("; ")])
        }
    }

    // ── the file ────────────────────────────────────────────────────────
    property bool _reload: false
    function write() {
        save.stop()
        store.setText("-- Written by HyprSettings.qml (quick settings), read by nx769j.lua\n"
            + Object.keys(overrides).map(k => k + " = " + overrides[k] + "\n").join(""))
    }
    Timer { id: save; interval: 400; onTriggered: root.write() }
    FileView {
        id: store
        path: Quickshell.env("HOME") + "/.local/state/nx769j-hypr.conf"
        printErrors: false
        onLoaded: {
            const o = {}
            for (const line of text().split("\n")) {
                const m = line.match(/^([\w.]+) = (.+)$/)
                if (m) o[m[1]] = m[2]
            }
            root.overrides = o
        }
        onSaved: if (root._reload) {
            root._reload = false
            Quickshell.execDetached(["hyprctl", "reload"])
            reread.restart()
        }
        onSaveFailed: err => console.warn("hyprland settings: not saved:", err)
    }
    Timer { id: reread; interval: 700; onTriggered: root.refresh() }

    // ── what Hyprland has now ───────────────────────────────────────────
    function refresh() { if (!reader.running) reader.running = true }
    Process {
        id: reader
        command: ["sh", "-c", 'hyprctl -j --batch "$1"; echo "@@"; hyprctl -j monitors', "sh",
                  root.options.map(o => "getoption " + o.replace(/\./g, ":")
                      .replace("general:col:", "general:col.")).join(" ; ")]
        stdout: StdioCollector {
            onStreamFinished: {
                const [opts, mons] = text.split("@@")
                const v = Object.assign({}, root.values)
                for (const block of opts.match(/\{[^{}]*\}/g) ?? []) {
                    try {
                        const o = JSON.parse(block)
                        const k = o.option.replace(/:/g, ".")
                        if (root._dirty[k] !== undefined) continue      // being changed
                        v[k] = o.css !== undefined ? parseInt(o.css)
                             : o.int ?? o.float ?? o.bool ?? o.str ?? o.gradient
                    } catch (err) { console.warn("hyprland settings:", err) }
                }
                try {
                    const m = JSON.parse(mons).find(x => x.name === "DSI-1")
                    if (m) v.hz = Math.round(m.refreshRate)
                } catch (err) {}
                root.values = v
            }
        }
    }
}
