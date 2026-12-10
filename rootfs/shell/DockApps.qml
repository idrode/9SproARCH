pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

// The dock's apps (kept in ~/.local/state/nx769j-dock.json) and the drag
// that changes them: long press an icon of the dock to move it, or to take
// it out and drop it outside (removed); long press an app of the drawer
// (AppDrawer.qml) and drop it on the dock (added).
//
// Whoever is pressed (a slot of Dock.qml, a cell of the drawer) keeps the
// touch until the finger lifts and reports it here in screen coordinates;
// Dock.qml makes room for the icon and DockDragLayer.qml draws it under the
// finger, over everything.
Singleton {
    id: root

    readonly property int max: 5

    // ── The list ────────────────────────────────────────────────────────
    // The name goes along: Droidloom gives an Android app another id when
    // it is installed again, the name finds it.
    property var stored: [
        { id: "org.gnome.Calls", name: "Calls" },
        { id: "sm.puri.Chatty", name: "Chats" },
        { id: "droidloom-36f590886c41d1c5d8c8dab319762dd3", name: "Telegram" },
        { id: "droidloom-70e834d7a99062fa43a9f672aa62a7d8", name: "Firefox" },
        { id: "kitty", name: "kitty" },
    ]
    function resolve(it) {
        if (DesktopEntries.byId(it.id)) return it.id
        if (it.id.startsWith("droidloom-")) {
            const e = DesktopEntries.applications.values.find(a => a.id.startsWith("droidloom-") && a.name === it.name)
            if (e) return e.id
        }
        return ""
    }
    // the ones installed, left to right. Desktop entries load after the
    // shell starts: touching the list re-runs this when it fills in.
    readonly property var ids: {
        DesktopEntries.applications.values.length
        const out = []
        for (const it of stored) {
            const id = resolve(it)
            if (id !== "" && !out.includes(id)) out.push(id)
        }
        return out.slice(0, max)
    }
    function commit(list) {
        const gone = stored.filter(it => resolve(it) === "")     // not installed now: kept, unseen
        stored = list.map(id => ({ id: id, name: DesktopEntries.byId(id)?.name ?? "" })).concat(gone)
        store.setText(JSON.stringify(stored, null, 1) + "\n")
    }
    FileView {
        id: store
        path: Quickshell.env("HOME") + "/.local/state/nx769j-dock.json"
        printErrors: false
        onLoaded: {
            try {
                const l = JSON.parse(text())
                if (Array.isArray(l)) root.stored = l.filter(it => it && typeof it.id === "string")
            } catch (err) {}
        }
    }

    // ── The drag ────────────────────────────────────────────────────────
    property var homeDock: null        // Dock.qml, the one that is not floating
    property bool active: false
    property bool moved: false         // false: held, still in its place
    property bool settling: false      // let go: flying to its slot, or fading away
    property string appId: ""
    property bool fromDock: false
    property var host: null            // the dock that makes room
    property real x: 0                 // the icon's centre, screen coordinates
    property real y: 0
    property real _x0: 0
    property real _y0: 0
    property bool over: false          // on the dock: at `target` when let go
    property int target: 0
    readonly property int from: active ? ids.indexOf(appId) : -1
    readonly property int others: ids.length - (from >= 0 ? 1 : 0)
    readonly property bool full: from < 0 && ids.length >= max

    function begin(id, dock, gx, gy) {
        if (settling) finish()
        appId = id; fromDock = dock !== null
        host = dock ?? homeDock
        x = _x0 = gx; y = _y0 = gy
        moved = false
        target = Math.max(0, ids.indexOf(id)); over = fromDock
        active = true
    }
    function move(gx, gy) {
        if (!active || settling) return
        x = gx; y = gy
        if (!moved && Math.hypot(gx - _x0, gy - _y0) < 10) return
        moved = true
        const t = full || !host ? -1 : host.slotAt(gx, gy)
        over = t >= 0
        if (over) target = t
    }
    function end() {
        if (!active || settling) return
        if (!moved) { active = false; return }
        settling = true
        if (over) { const c = host.slotCentre(target); x = c.x; y = c.y }
        settle.restart()
    }
    function cancel() { if (active && !settling) { active = false; moved = false } }
    function finish() {
        settle.stop()
        const rest = ids.filter(i => i !== appId)
        if (over) { rest.splice(target, 0, appId); commit(rest) }
        else if (fromDock) commit(rest)
        linger.restart()
        active = false; settling = false; moved = false
    }
    Timer { id: settle; interval: 170; onTriggered: root.finish() }
    // after a drop the dock stays a moment over the apps, to see the result
    Timer { id: linger; interval: 900 }
    readonly property bool showing: active || linger.running
}
