pragma Singleton

import Quickshell
import Quickshell.Hyprland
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

    readonly property int max: 4

    // An app that is already open comes back: out of its icon (Minimise.qml),
    // spot: {x, y, s, home, dock}, where that is. False: it has to be launched.
    // fresh: another window, if the app can (an Android one cannot). The
    // terminal always opens another one.
    readonly property var alwaysNew: ["kitty"]
    property var riser: null
    function raise(entry, spot, fresh) {
        if (!entry || alwaysNew.includes(entry.id) || (fresh && !entry.id.startsWith("droidloom-"))) return false
        const id = entry.id.toLowerCase(), cls = (entry.startupClass || "").toLowerCase()
        const age = t => { const f = t.lastIpcObject ? t.lastIpcObject.focusHistoryID : undefined; return f === undefined ? 999 : f }
        const t = Hyprland.toplevels.values.filter(t => {
            const app = t.wayland ? t.wayland.appId || "" : ""
            if (app === "") return false
            if (app.toLowerCase() === id || app.toLowerCase() === cls) return true
            const found = DesktopEntries.heuristicLookup(app)
            return !!found && found.id === entry.id
        }).sort((a, b) => age(a) - age(b))[0]
        if (!t) return false
        if (riser) riser.open(t, spot || null, entry)
        else Hyprland.dispatch('hl.dsp.focus({ window = "address:0x' + t.address.replace(/^0x/, "") + '" })')
        return true
    }

    // ── The list ────────────────────────────────────────────────────────
    // The name goes along: Droidloom gives an Android app another id when
    // it is installed again, the name finds it.
    property var stored: [
        { id: "org.gnome.Calls", name: "Calls" },
        { id: "sm.puri.Chatty", name: "Chats" },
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

    // ── The rest of the row ─────────────────────────────────────────────
    // Apps past the fixed ones, reached by sliding the dock sideways
    // (~/.local/state/nx769j-dock-more.json; chosen in DockMoreSheet.qml).
    // One that is also a fixed one stays in the list, unseen.
    property var moreStored: [
        { id: "infinitefusion", name: "Infinite Fusion" },
        { id: "droidloom-70e834d7a99062fa43a9f672aa62a7d8", name: "Firefox" },
        { id: "nx769j-fondos", name: "Fondos" },
        { id: "hyperv-nativa", name: "hyperV" },
    ]
    readonly property var more: {
        DesktopEntries.applications.values.length
        const out = []
        for (const it of moreStored) {
            const id = resolve(it)
            if (id !== "" && !out.includes(id) && !ids.includes(id)) out.push(id)
        }
        return out
    }
    function toggleMore(id) {
        const list = more.includes(id) ? more.filter(i => i !== id) : more.concat([id])
        const unseen = moreStored.filter(it => { const r = resolve(it); return r === "" || ids.includes(r) })
        moreStored = list.map(i => ({ id: i, name: DesktopEntries.byId(i)?.name ?? "" })).concat(unseen)
        moreStore.setText(JSON.stringify(moreStored, null, 1) + "\n")
    }
    FileView {
        id: moreStore
        path: Quickshell.env("HOME") + "/.local/state/nx769j-dock-more.json"
        printErrors: false
        onLoaded: {
            try {
                const l = JSON.parse(text())
                if (Array.isArray(l)) root.moreStored = l.filter(it => it && typeof it.id === "string")
            } catch (err) {}
        }
    }

    // ── The drag ────────────────────────────────────────────────────────
    property var homeDock: null        // Dock.qml, the one that is not floating
    // an app on its way to its icon (Minimise.qml): not drawn there meanwhile
    property var arriving: []
    property bool arrivingHome: false   // to the home screen, not the dock
    property real reveal: 1             // the home screen coming in behind it, 0..1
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
    // The home screen (Home.qml): off the dock, an app is let go on one of
    // its cells: a free cell takes it, another app makes a folder with it,
    // a folder takes it in. homeSource: the home item it comes from (-1:
    // the drawer or the dock).
    property var home: null
    property int homeSource: -1
    property var folderSource: null    // {index, app}: an app of an open folder
    property var homeCell: null        // {col, row} under the finger, or null
    property bool landing: false       // let go on the home screen: lands there
    property real landSize: Theme.dockIcon         // and its size there (a folder's small icon: smaller)
    property var _drop: null           // what finish() does on the home screen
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
        // an app of the open folder: inside its card it only moves there;
        // out of it, the folder closes and it goes on like any other
        if (folderSource && home && home.insideCard(gx, gy)) { over = false; homeCell = null; return }
        if (folderSource && home) home.leaveFolder()
        const t = full || !host ? -1 : host.slotAt(gx, gy)
        over = t >= 0
        if (over) target = t
        homeCell = !over && home ? home.cellFor(gx, gy, homeSource) : null
    }
    function end() {
        if (!active || settling) return
        if (!moved) { active = false; homeSource = -1; folderSource = null; if (home) home.dragDone(); return }
        settling = true
        _drop = null
        if (folderSource && home && home.insideCard(x, y)) {                  // another place in the folder
            const s = home.folderSlotAt(x, y), c = home.folderSlotCentre(s); x = c.x; y = c.y; landSize = Theme.homeIcon
            landing = true
            _drop = { reorder: s }
        } else if (over) {
            const c = host.slotCentre(target); x = c.x; y = c.y
            if (homeSource >= 0 && home) _drop = { remove: homeSource }       // home -> dock
            else if (folderSource && home) _drop = { folderRemove: true }    // folder -> dock
        } else if (homeCell && home) {
            const l = home.landingFor(appId, homeCell, homeSource, folderSource ? folderSource.index : -1)
            x = l.x; y = l.y; landSize = l.s
            landing = true
            _drop = { cell: homeCell, source: homeSource }
        } else if (homeSource >= 0 && home) {
            if (home.inRemoveZone(x, y)) _drop = { remove: homeSource }      // "Quitar"
            else { const c = home.itemCentre(homeSource); x = c.x; y = c.y; landSize = Theme.homeIcon; landing = true }   // back
        } else if (folderSource && home) {
            if (home.inRemoveZone(x, y)) _drop = { folderRemove: true }
            else { const l = home.backInto(folderSource.index, appId); x = l.x; y = l.y; landSize = l.s; landing = true }   // back in
        }
        settle.restart()
    }
    function cancel() {
        if (active && !settling) { active = false; moved = false; homeSource = -1; folderSource = null; homeCell = null; if (home) home.dragDone() }
    }
    function finish() {
        settle.stop()
        const rest = ids.filter(i => i !== appId)
        if (over) { rest.splice(target, 0, appId); commit(rest) }
        else if (fromDock && !(landing && _drop === null)) commit(rest)
        if (_drop && home) {
            const f = folderSource ? folderSource.index : -1
            if (_drop.reorder !== undefined) home.folderMove(f, appId, _drop.reorder)
            else if (_drop.cell) home.drop(appId, _drop.cell, _drop.source, f)
            else if (_drop.folderRemove) home.folderRemove(f, appId)
            else home.removeAt(_drop.remove)
        }
        _drop = null; homeSource = -1; folderSource = null; homeCell = null; landing = false; landSize = Theme.dockIcon
        if (home) home.dragDone()
        linger.restart()
        active = false; settling = false; moved = false
    }
    Timer { id: settle; interval: 290; onTriggered: root.finish() }
    // after a drop the dock stays a moment over the apps, to see the result
    Timer { id: linger; interval: 900 }
    readonly property bool showing: active || linger.running
}
