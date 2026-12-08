pragma Singleton
// Calendar events and their alarms (the island's date page, DatePage.qml,
// adds and removes them; AlarmRinger.qml shows the one ringing).
//
// Stored in ~/.local/share/nx769j-events.json, a list of
//   { id, title, at (ms since the epoch), alarm (minutes before, -1 = none),
//     fired (rang already), snooze (ms, 0 = none) }
//
// Ringing: every 2 s the due alarms are checked (fine after a resume too).
// Quickshell does not run while the phone sleeps, so every pending alarm
// time also goes, in seconds, one per line, to ~/.local/state/nx769j-alarms:
// the root path unit nx769j-alarm-wake turns them into systemd timers with
// WakeSystem=true (RTC), 45 s early. From a minute before an alarm until it
// is dealt with, a "block" sleep inhibitor keeps hypridle / nx769j-autosleep
// from putting the phone back to sleep.
//
// While ringing: screen on (nx769j-screen on), the sound in a loop, and
// $XDG_RUNTIME_DIR/nx769j-alarm-ringing = "HH:MM<TAB>title" so the lock
// screen (nx769j-greeter --lock) shows it too; its buttons write "stop" or
// "snooze" to $XDG_RUNTIME_DIR/nx769j-alarm-cmd. Stops alone after 5 min.
import Quickshell
import Quickshell.Io
import QtQuick

Singleton {
    id: root

    readonly property string home: Quickshell.env("HOME")
    readonly property string runDir: Quickshell.env("XDG_RUNTIME_DIR")
    readonly property string sound: "/usr/share/sounds/freedesktop/stereo/alarm-clock-elapsed.oga"
    readonly property int snoozeMinutes: 5

    property var events: []
    property var ringing: null          // the event ringing, or null
    property bool imminent: false       // an alarm in the next minute
    property bool editing: false        // the date page's form is open (keyboard focus)

    // ── The list ────────────────────────────────────────────────────────
    function dueOf(e) { return e.snooze > 0 ? e.snooze : e.at - e.alarm * 60000 }
    function pending(e) { return e.alarm >= 0 && !e.fired }

    function sameDay(ms, y, m, d) {
        const t = new Date(ms)
        return t.getFullYear() === y && t.getMonth() === m && t.getDate() === d
    }
    function dayEvents(y, m, d) {
        return events.filter(e => sameDay(e.at, y, m, d))
    }
    function hasEvents(y, m, d) {
        return events.some(e => sameDay(e.at, y, m, d))
    }

    function add(title, at, alarm) {
        const e = { id: String(Date.now()), title: title, at: at, alarm: alarm,
                    // an alarm already past when it is saved never rings
                    fired: alarm >= 0 && at - alarm * 60000 <= Date.now(), snooze: 0 }
        events = events.concat([e]).sort((a, b) => a.at - b.at)
        save()
    }
    function remove(id) {
        if (ringing && ringing.id === id) stop()
        events = events.filter(e => e.id !== id)
        save()
    }
    function update(id, f) {
        events = events.map(e => { if (e.id !== id) return e; const c = Object.assign({}, e); f(c); return c })
    }

    function save() {
        store.setText(JSON.stringify(events, null, 1) + "\n")
        const now = Date.now()
        const due = events.filter(e => pending(e) && dueOf(e) > now)
                          .map(e => Math.floor(dueOf(e) / 1000))
        wake.setText(due.join("\n") + "\n")
        check()
    }

    FileView {
        id: store
        path: root.home + "/.local/share/nx769j-events.json"
        onLoaded: {
            try { root.events = JSON.parse(text()) } catch (err) { root.events = [] }
            // missed while off: more than 30 min late is not rung any more
            root.check()
        }
        onLoadFailed: root.events = []
    }
    FileView { id: wake; path: root.home + "/.local/state/nx769j-alarms" }

    // ── Ringing ─────────────────────────────────────────────────────────
    function check() {
        const now = Date.now()
        let soon = false
        for (const e of events) {
            if (!pending(e)) continue
            const due = dueOf(e)
            if (due <= now) {
                if (now - due > 30 * 60000) { update(e.id, c => c.fired = true); save(); return }
                if (!ringing) ring(e)
                return
            }
            if (due - now < 60000) soon = true
        }
        imminent = soon
    }
    Timer { interval: 2000; running: true; repeat: true; onTriggered: root.check() }

    function ring(e) {
        update(e.id, c => { c.fired = true; c.snooze = 0 })
        ringing = events.find(x => x.id === e.id)
        save()
        ringFile.setText(Qt.formatDateTime(new Date(e.at), "HH:mm") + "\t" + e.title + "\n")
        Quickshell.execDetached(["nx769j-screen", "on"])
        autoStop.restart()
    }
    function stop() {
        if (!ringing) return
        ringing = null
        ringFile.setText("\n")
        autoStop.stop()
    }
    function snooze() {
        if (!ringing) return
        const id = ringing.id
        stop()
        update(id, c => { c.fired = false; c.snooze = Date.now() + root.snoozeMinutes * 60000 })
        save()
    }
    Timer { id: autoStop; interval: 5 * 60000; onTriggered: root.stop() }

    FileView { id: ringFile; path: root.runDir + "/nx769j-alarm-ringing" }
    // the lock screen's buttons
    FileView {
        id: cmdFile
        path: root.runDir + "/nx769j-alarm-cmd"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            const c = text().trim()
            if (c === "") return
            if (c.startsWith("snooze")) root.snooze()
            else if (c.startsWith("stop")) root.stop()
            setText("\n")
        }
    }

    Process {      // the sound, over and over, until stopped
        running: root.ringing !== null
        // killed mid-sound: the trap stops pw-play too
        command: ["sh", "-c", "trap 'kill $p 2>/dev/null; exit' TERM INT; " +
                  "while :; do pw-play '" + root.sound + "' & p=$!; wait $p; sleep 0.3; done"]
    }
    Process {      // no sleep while ringing or about to
        running: root.ringing !== null || root.imminent
        command: ["systemd-inhibit", "--what=sleep:idle", "--who=Alarma",
                  "--why=Alarma del calendario", "--mode=block", "sleep", "infinity"]
    }

    // qs ipc call events test <title> <minutes from now> | stop | snooze
    IpcHandler {
        target: "events"
        function test(title: string, minutes: int) {
            root.add(title, Date.now() + minutes * 60000, 0)
        }
        function stop() { root.stop() }
        function snooze() { root.snooze() }
    }

    Component.onCompleted: {
        ringFile.setText("\n")
        cmdFile.setText("\n")
    }
}
