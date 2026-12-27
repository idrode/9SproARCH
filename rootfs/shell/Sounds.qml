pragma Singleton
// One volume for each kind of sound (SoundPanel.qml). PipeWire has a single
// output volume, so it is swapped: when a ringtone, an alarm or a call
// starts, the current one is put away and that kind's level applied; when it
// ends, the music's comes back. A kind never touched follows the general
// volume, as before. Android apps play through their own streams: ring,
// notification and alarm are also set there over adb.
import Quickshell
import Quickshell.Io
import QtQuick

Singleton {
    id: root

    property var levels: ({})           // call, ring, notif, alarm: 0..1 once chosen
    property real media: -1             // the music's, while another kind sounds
    property bool mediaMuted: false
    property bool panelOpen: false      // SoundPanel.qml shows: no side bar
    property bool switching: false      // our own change of volume: no side bar

    readonly property string mode: InCall.active ? "call"
        : Events.ringing !== null ? "alarm"
        : Notifs.call !== null && !Notifs.silenced && !Silence.on ? "ring" : "media"
    property string _cur: "media"       // the kind the output volume is now

    function level(kind) {
        if (kind === _cur) return Status.volume
        const general = media >= 0 ? media : Status.volume
        if (kind === "media") return general
        return levels[kind] !== undefined ? levels[kind] : general
    }
    function keep(kind, v) {
        const l = Object.assign({}, levels)
        l[kind] = v
        levels = l
        saver.restart()
    }
    function set(kind, v) {
        v = Math.max(0, Math.min(1, v))
        if (kind === _cur) Status.setVolume(v)
        else if (kind === "media") media = v
        if (kind !== "media") keep(kind, v)
        else saver.restart()
    }

    function quiet() { switching = true; quietTimer.restart() }
    Timer { id: quietTimer; interval: 800; onTriggered: root.switching = false }

    onModeChanged: {
        if (mode === _cur) return
        quiet()
        if (_cur === "media") { media = Status.volume; mediaMuted = Status.muted }
        else if (levels[_cur] !== undefined) keep(_cur, Status.volume)     // changed with the keys
        _cur = mode
        if (mode === "media") restore()
        else if (levels[mode] !== undefined) Status.setVolume(levels[mode])
        save()
    }
    function restore() {
        if (media < 0 || !Status.sink || !Status.sink.audio) return
        quiet()
        Status.sink.audio.volume = media
        Status.sink.audio.muted = mediaMuted
        media = -1
        save()
    }

    // ── kept across restarts ────────────────────────────────────────────
    function save() {
        store.setText(JSON.stringify({ levels: levels, media: media, muted: mediaMuted }) + "\n")
    }
    Timer { id: saver; interval: 500; onTriggered: root.save() }
    FileView {
        id: store
        path: Quickshell.env("HOME") + "/.local/state/nx769j-sounds.json"
        blockLoading: true
        printErrors: false
    }
    Component.onCompleted: {
        try {
            const s = JSON.parse(store.text())
            levels = s.levels || {}
            media = s.media !== undefined ? s.media : -1
            mediaMuted = !!s.muted
        } catch (e) {}
    }
    // restarted in the middle of a ringtone: give the music its volume back
    Timer { interval: 4000; running: true; onTriggered: if (root._cur === "media") root.restore() }

    // qs ipc call sounds set <kind> <percent> | get <kind>   (tests)
    IpcHandler {
        target: "sounds"
        function set(kind: string, percent: int) { root.set(kind, percent / 100) }
        function get(kind: string): int { return Math.round(root.level(kind) * 100) }
    }

    // ── Android's streams ───────────────────────────────────────────────
    readonly property var streams: ({ ring: [2, 7], notif: [5, 7], alarm: [4, 7] })
    property var _queue: []
    function toAndroid(kind) {
        const s = streams[kind]
        if (!s || levels[kind] === undefined) return
        if (Silence.on && kind !== "alarm") return      // setting it would un-silence Android
        const min = kind === "alarm" ? 1 : 0
        _queue = _queue.filter(q => q[0] !== s[0]).concat([[s[0], Math.max(min, Math.round(levels[kind] * s[1]))]])
        next()
    }
    function next() {
        if (adb.running || _queue.length === 0) return
        const q = _queue[0]
        _queue = _queue.slice(1)
        adb.command = ["timeout", "10", "adb", "-s", Quickshell.env("NX769J_ADB") || "10.177.0.2:5555",
                       "shell", "cmd", "media_session", "volume", "--stream", "" + q[0], "--set", "" + q[1]]
        adb.running = true
    }
    Process { id: adb; onExited: root.next() }
    // the side switch off again: Android takes its own back, then ours
    Connections { target: Silence; function onOnChanged() { if (!Silence.on) later.restart() } }
    Timer { id: later; interval: 3000; onTriggered: { root.toAndroid("ring"); root.toAndroid("notif") } }
}

