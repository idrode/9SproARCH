// The home screen, like Android's: a grid of apps and folders over the
// wallpaper, under the windows (WlrLayer.Bottom; it takes a touch when the
// workspace has no window, or only floating ones). Not drawn in the
// workspace overview (the scrolloverview plugin leaves it out).
//
//  * An app: tap opens it. Long press: a menu above it ("Info de la app",
//    "Quitar"); drag without lifting and the menu goes, the app moves: to
//    another cell, onto another app (they make a folder, as on Android),
//    onto a folder (it goes in), onto the dock, or onto "Quitar" at the top
//    (off the home screen; the app stays installed).
//  * From the app drawer or the dock: long press an app and let it go on
//    the home screen, the same way (DockApps.qml carries the icon and asks
//    cellFor / cellCentre / drop here).
//  * A folder: tap opens it in the middle of the screen; its icons fly out
//    of the tile growing, and back in shrinking when it closes. Long press
//    and drag moves it (or "Quitar"). Opened: long press an app for the same
//    menu ("Quitar" takes it out of the folder); drag it inside the folder
//    to change its place, or out of it (the folder closes) to put it on the
//    home screen, in another folder or on the dock. A folder left with one
//    app becomes that app again.
//
//  * A widget (CryptoWidget.qml: prices from hyperV, one coin or a list;
//    MusicWidget.qml: the song of Lemon, its keys work in place)
//    takes several cells. A long press on an empty place makes one
//    (WidgetSheet.qml). Tap: the app on that coin. Long press: "Editar" /
//    "Quitar"; drag moves it to where it fits.
//
// Pages, as on Android: the grid goes on to the right. Something carried to
// the right edge and held there a moment goes to the next page (a new one
// past the last); to the left edge, back. A swipe sideways, on an empty
// place or on an icon, changes page with the finger. An item's `page` (none:
// the first) is the same upright and on its side. A page left empty goes
// away, but for the first one.
//
// On its side the screen has another grid. col and row are always the place
// with the phone upright; on its side each item goes to the free cell most
// like it (`places`), and upright again it is where it was. One moved with
// the phone on its side keeps that place for the next time (`land`), and its
// upright place does not change.
//
// Kept in ~/.local/state/nx769j-home.json: { items: [ {uid, page, col, row, app}
// or {uid, col, row, folder: {title, apps}} or {uid, col, row, widget: {type:
// "coin"|"list"|"music", symbols}} (col, row: its top left cell) ] }, each maybe with land: {col,
// row} (desktop entry ids). The first time
// it starts from the folder of nx769j-home-folder.json (the folder before
// the grid).
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import QtQuick

Scope {
    id: root

    required property var screen
    required property var drawer    // app drawer: a swipe up on an empty place
    required property var panel     // quick settings: a swipe down there

    property var items: []
    // the screen as the grid sees it (the home layer's size)
    property real sw: 558
    property real sh: 1240

    // ── Pages ───────────────────────────────────────────────────────────
    property int curPage: 0
    property real scroll: 0                                      // the page on screen, moving: 0.5, half way to the second
    readonly property int pages: items.reduce((n, it) => Math.max(n, pageOf(it) + 1), 1)
    function pageOf(it) { return it && it.page > 0 ? it.page : 0 }
    function goPage(p, speed) {                                  // speed: pages per second, the finger's
        curPage = Math.max(0, p)
        if (speed !== undefined) pageAnim.v = speed; else if (!pageAnim.running) pageAnim.v = 0
        pageAnim.to = curPage; pageAnim.start()
    }
    function clampPage() { if (curPage >= pages) goPage(pages - 1) }
    // a spring that goes on at the speed the finger had
    FrameAnimation {
        id: pageAnim
        property real to: 0
        property real v: 0
        onTriggered: {
            const dt = Math.min(0.034, frameTime), n = Math.max(1, Math.ceil(dt / 0.004)), f = 17
            let p = root.scroll
            for (let i = 0; i < n; i++) { v += (f * f * (to - p) - 2 * f * v) * dt / n; p += v * dt / n }
            if (Math.abs(p - to) < 0.0008 && Math.abs(v) < 0.02) { p = to; v = 0; stop() }
            root.scroll = p
        }
    }
    // the swipe sideways (x: screen coordinates)
    QtObject {
        id: pageSwipe
        property bool on: false
        property real x0: 0
        property real from: 0
        property var track: []                   // the last 100 ms of the finger, for its speed
        function begin(x) { pageAnim.stop(); on = true; x0 = x; from = root.scroll; track = [{ t: Date.now(), x: x }] }
        function move(x) {
            if (!on) return
            const now = Date.now()
            track = track.filter(s => now - s.t < 100).concat([{ t: now, x: x }])
            const s = from - (x - x0) / root.sw, end = root.pages - 1
            root.scroll = s < 0 ? s * 0.3 : s > end ? end + (s - end) * 0.3 : s      // past the ends: it resists
        }
        // a flick, or a tenth of the screen, is enough; back the other way: stays
        function end() {
            if (!on) return
            on = false
            const now = Date.now(), t = track.filter(s => now - s.t < 100)
            const v = t.length > 1 ? (t[0].x - t[t.length - 1].x) / Math.max(16, now - t[0].t) : 0     // px per ms, + to the next page
            const d = root.scroll - root.curPage, dir = d > 0 ? 1 : -1, flick = Math.abs(v) > 0.15
            const go = Math.abs(d) > 0.005 && (flick ? v * dir > 0 : Math.abs(d) > 0.1)
            root.goPage(Math.max(0, Math.min(root.pages - 1, root.curPage + (go ? dir : 0))), v * 1000 / root.sw)
        }
    }
    // something carried, held at a side edge: the page on that side
    readonly property int edgeRoom: 28
    readonly property int edgeSide: {
        const f = folderDrag.on
        if (!usable || opened >= 0 || !(f || (DockApps.active && DockApps.moved && !DockApps.settling && !DockApps.over))) return 0
        const x = f ? folderDrag.x : DockApps.x
        if (inRemoveZone(x, f ? folderDrag.y : DockApps.y)) return 0
        const side = x > sw - edgeRoom ? 1 : x < edgeRoom ? -1 : 0
        if (side < 0) return curPage > 0 ? -1 : 0
        // past the last page a new one, unless the last has only what is carried
        const own = f ? folderDrag.index : DockApps.homeSource
        return side > 0 && (curPage < pages - 1 || items.some((it, i) => i !== own && pageOf(it) === curPage)) ? 1 : 0
    }
    Timer {
        property bool again: false               // still there: a little longer for the next one
        interval: again ? 1000 : 600; repeat: true
        running: root.edgeSide !== 0
        onRunningChanged: if (!running) again = false
        onTriggered: {
            root.goPage(root.curPage + root.edgeSide)
            again = true
            if (folderDrag.on) folderDrag.cell = root.carriedCell()
            else DockApps.homeCell = root.cellFor(DockApps.x, DockApps.y, DockApps.homeSource)
        }
    }
    // where the folder or widget carried would go
    function carriedCell() {
        const it = items[folderDrag.index], x = folderDrag.x, y = folderDrag.y
        if (it && it.widget) return inRemoveZone(x, y) ? null : widgetCell(folderDrag.index, x - folderDrag.gx, y - folderDrag.gy)
        const c = cellFor(x, y, folderDrag.index)
        return c && indexAt(c.col, c.row) < 0 ? c : null         // a folder: only a free cell (or it stays)
    }

    // ── The grid ────────────────────────────────────────────────────────
    readonly property real marginX: 12 + Theme.sideW       // on the left; 12 on the right (noctara: beside its bar)
    readonly property bool wide: sw > sh                         // on its side
    readonly property int cols: wide ? wideCols : uprightCols
    readonly property real cellW: (sw - marginX - 12) / cols
    readonly property int cellH: wide ? 106 : 118                // on its side: three rows
    readonly property int top: Theme.barHeight + (wide ? 36 : 50)              // room for "Quitar" above
    readonly property int bottomRoom: Theme.navHeight + Theme.dockMargin + Theme.dockHeight + (wide ? 0 : 8)
    readonly property int rows: Math.max(1, Math.floor((sh - top - bottomRoom) / cellH))
    // the upright grid, also while on its side; there, more columns if
    // they do not all fit (never one left out)
    readonly property int uprightCols: 4
    readonly property int uprightRows: Math.max(1, Math.floor((Math.max(sw, sh) - top - bottomRoom) / 118))
    readonly property int wideCols: {
        let c = 7
        while (wide && c < 14 && Object.keys(placesFor(items, true, c, rows)).length < items.length) c++
        return c
    }
    readonly property int iconSize: Theme.homeIcon               // 76
    readonly property int tileSize: iconSize                     // a folder: as big as an app
    readonly property color folderBack: Theme.name === "negro" ? Theme.frost : Theme.pick("#000000", Theme.dockBack)
    readonly property int folderLine: Theme.name === "negro" ? 1 : Theme.line(0)
    readonly property color folderEdge: Theme.name === "negro" ? Theme.hair : Theme.ink
    readonly property int miniIcon: 32                           // 2 x 32 + 4: 4 px of tile round them

    // where the icon of one of these desktop ids is, for minimising into it
    // (Gestures.qml): {x, y, s}, its centre and size; null if it has none here.
    // On another page: goes to that page
    function iconSpot(ids) {
        const has = a => ids.includes(a)
        const near = items.map((_, i) => i).sort((a, b) => Math.abs(pageOf(items[a]) - curPage) - Math.abs(pageOf(items[b]) - curPage))
        for (const i of near) {
            const it = items[i], k = it.folder ? it.folder.apps.findIndex(has) : -1
            if (!has(it.app) && k < 0) continue
            if (pageOf(it) !== curPage) goPage(pageOf(it))
            const cell = placeOf(it), c = centreOf(cell.col, cell.row)
            if (k < 0) return { x: c.x, y: c.y, s: iconSize }
            if (k > 3) return { x: c.x, y: c.y, s: tileSize }     // not among the four the folder shows
            return miniAt(cell.col, cell.row, k, it.folder.apps.length)
        }
        return null
    }

    // the centre of an icon in a cell, screen coordinates
    function centreOf(col, row) {
        return Qt.point(marginX + (col + 0.5) * cellW, top + row * cellH + 10 + tileSize / 2)
    }
    // the same for a cell of any page, as seen from the one shown
    function cellCentre(c) { const p = centreOf(c.col, c.row); return Qt.point(p.x + ((c.page || 0) - curPage) * sw, p.y) }
    function itemCentre(i) {
        const it = items[i]
        return it ? cellCentre(placeOf(it)) : Qt.point(sw / 2, sh / 2)
    }
    function cellAt(gx, gy) {
        const col = Math.floor((gx - marginX) / cellW)
        const row = Math.floor((gy - top) / cellH)
        if (col < 0 || col >= cols || row < 0 || row >= rows) return null
        return { col: col, row: row, page: curPage }
    }
    // ── Where each item is now: uid -> {col, row, page} ─────────────────
    readonly property var places: placesFor(items, wide, cols, rows)
    function placeOf(it) { return places[it.uid] || { col: 0, row: 0, page: pageOf(it) } }
    // how many cells it takes
    readonly property var single: ({ w: 1, h: 1 })
    function spanOf(widget) {
        if (widget.type === "music") return { w: 4, h: 1 }
        const n = widget.type === "list" ? widget.symbols.length : 1
        return { w: n > 4 ? 4 : 2, h: n > 2 ? 2 : 1 }
    }
    function span(it) { return it && it.widget ? spanOf(it.widget) : single }
    function take(taken, c, s) { for (let y = 0; y < s.h; y++) for (let x = 0; x < s.w; x++) taken[(c.col + x) + "," + (c.row + y)] = true }
    function fits(taken, col, row, s, cols, rows) {
        if (col < 0 || row < 0 || col + s.w > cols || row + s.h > rows) return false
        for (let y = 0; y < s.h; y++) for (let x = 0; x < s.w; x++) if (taken[(col + x) + "," + (row + y)]) return false
        return true
    }
    // Those with a place of their own in this grid take it; the others, the
    // big ones first and in reading order, the free cells nearest the same
    // spot of the screen.
    function placesFor(list, wide, cols, rows) {
        const out = {}, byPage = {}
        for (const it of list) (byPage[pageOf(it)] = byPage[pageOf(it)] || []).push(it)
        for (const p in byPage) {
            const o = pagePlaces(byPage[p], wide, cols, rows)
            for (const uid in o) { o[uid].page = Number(p); out[uid] = o[uid] }
        }
        return out
    }
    function pagePlaces(list, wide, cols, rows) {
        const out = {}, taken = {}, rest = []
        for (const it of list) {
            const c = wide ? it.land : it
            if (c && fits(taken, c.col, c.row, span(it), cols, rows)) {
                take(taken, c, span(it))
                out[it.uid] = { col: c.col, row: c.row }
            } else rest.push(it)
        }
        const size = it => span(it).w * span(it).h
        rest.sort((a, b) => size(b) - size(a) || a.row - b.row || a.col - b.col)
        for (const it of rest) {
            const c = wide ? alike(it, uprightCols, uprightRows, cols, rows, taken, span(it)) : nearest(it.col, it.row, cols, rows, taken, span(it))
            if (!c) continue
            take(taken, c, span(it))
            out[it.uid] = c
        }
        return out
    }
    // the free cell of a grid most like cell c of another one
    function alike(c, fromCols, fromRows, toCols, toRows, taken, s) {
        s = s || single
        return nearest((c.col + s.w / 2) / fromCols * toCols - s.w / 2, (c.row + s.h / 2) / fromRows * toRows - s.h / 2, toCols, toRows, taken, s)
    }
    function nearest(x, y, cols, rows, taken, s) {
        let best = null, bd = Infinity
        for (let row = 0; row < rows; row++)
            for (let col = 0; col < cols; col++) {
                const d = Math.hypot(col - x, row - y)
                if (d < bd - 0.001 && fits(taken, col, row, s || single, cols, rows)) { bd = d; best = { col: col, row: row } }
            }
        return best
    }
    // the cells of the page shown taken now, but for item i
    function takenBut(i) {
        const t = {}
        items.forEach((it, k) => { if (k !== i && pageOf(it) === curPage && places[it.uid]) take(t, places[it.uid], span(it)) })
        return t
    }
    // the upright place for something put in a cell with the phone on its side
    function uprightFor(list, cell, s) {
        const taken = {}
        for (const o of list) if (pageOf(o) === (cell.page || 0)) take(taken, o, span(o))
        return alike(cell, cols, rows, uprightCols, uprightRows, taken, s) || { col: 0, row: 0 }
    }
    // item i of the list goes to a cell of the grid on screen
    function moveTo(list, i, cell) {
        const page = cell.page || 0
        if (!wide) {
            const it = Object.assign({}, list[i], { col: cell.col, row: cell.row, page: page })
            delete it.land               // on its side: again the place most like this one
            list[i] = it
            return list
        }
        // on its side: the others stay where they are seen, too
        const up = pageOf(list[i]) === page ? {} : uprightFor(list, cell, span(list[i]))
        return list.map((it, k) => {
            if (k === i) return Object.assign({}, it, up, { page: page, land: { col: cell.col, row: cell.row } })
            const p = placeOf(it)
            return Object.assign({}, it, { land: { col: p.col, row: p.row } })
        })
    }
    // a new item in a cell of the grid on screen: with an upright place too
    function newItem(list, cell, what) {
        const it = Object.assign({ uid: newUid(), col: cell.col, row: cell.row, page: cell.page || 0 }, what)
        if (!wide) return it
        const up = uprightFor(list, cell, span(it))
        return Object.assign(it, { col: up.col, row: up.row, land: { col: cell.col, row: cell.row } })
    }
    function indexIn(list, col, row, page) { return list.findIndex(it => {
        const p = placeOf(it), s = span(it)
        return pageOf(it) === page && col >= p.col && col < p.col + s.w && row >= p.row && row < p.row + s.h
    }) }
    function indexAt(col, row) { return indexIn(items, col, row, curPage) }     // on the page shown

    // ── Widgets ─────────────────────────────────────────────────────────
    // a widget made (i: -1) or changed; false: there is no room for it
    function putWidget(i, widget, cell) {
        const s = spanOf(widget), old = i >= 0 ? items[i] : null
        const at = old ? placeOf(old) : cell || { col: 0, row: 0 }
        const c = nearest(at.col, at.row, cols, rows, takenBut(i), s)
        if (!c) return false
        c.page = curPage
        let list = items.slice()
        if (old) {
            list[i] = Object.assign({}, old, { widget: widget })
            if (c.col !== at.col || c.row !== at.row) list = moveTo(list, i, c)
        } else list.push(newItem(list, c, { widget: widget }))
        commit(list)
        return true
    }
    function newWidget(cell, type) { closeFolder(); menu = null; widgetSheet.show(-1, cell, type) }
    // (in one call: closing the menu destroys the button that asked for it)
    function editWidget(i) { menu = null; widgetSheet.show(i, null) }
    // where a widget carried would land: its top left cell, if it fits there
    function widgetCell(i, left, top) {
        const s = span(items[i])
        const col = Math.max(0, Math.min(cols - s.w, Math.round((left - marginX) / cellW)))
        const row = Math.max(0, Math.min(rows - s.h, Math.round((top - root.top) / cellH)))
        return fits(takenBut(i), col, row, s, cols, rows) ? { col: col, row: row, page: curPage } : null
    }
    Binding { target: Crypto; property: "seen"; value: root.usable }
    Binding { target: Crypto; property: "wanted"; value: [].concat(...root.items.filter(it => it.widget).map(it => it.widget.symbols)) }
    WidgetSheet { id: widgetSheet; screen: root.screen; home: root }

    // ── For DockApps.qml ────────────────────────────────────────────────
    // Touches: with no window, or only floating ones (the icons show around
    // them; Hyprland gives the window its own touches). Not behind tiled
    // ones: a tap in the gap between two would open an app.
    readonly property bool usable: {
        const ws = Hyprland.focusedWorkspace
        return !ws || !ws.toplevels || ws.toplevels.values.every(t => t.lastIpcObject && t.lastIpcObject.floating === true)
    }
    // Quickshell does not ask again by itself when a window starts or stops floating
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (["openwindow", "changefloatingmode", "movewindowv2", "workspacev2"].includes(event.name)) askWindows.restart()
        }
    }
    Timer { id: askWindows; interval: 40; running: true; onTriggered: Hyprland.refreshToplevels() }
    function cellFor(gx, gy, source) {
        if (!usable || inRemoveZone(gx, gy)) return null
        const c = cellAt(gx, gy)
        const on = c ? indexAt(c.col, c.row) : -1
        return on >= 0 && items[on].widget ? null : c      // not onto a widget
    }
    // Where an app let go lands, and its size there: a free cell (or the
    // same app): the cell, full size; a folder: its small place in the tile
    // once it is in; another app: the second place of the new folder.
    function miniAt(col, row, k, n) {
        const c = centreOf(col, row), m = miniPlace(k, n)
        return { x: c.x + m.x, y: c.y + m.y, s: m.s }
    }
    function landingFor(appId, cell, source, fromFolder) {
        const t = indexAt(cell.col, cell.row)
        const c = centreOf(cell.col, cell.row)
        const full = { x: c.x, y: c.y, s: iconSize }
        if (t < 0 || t === source) return full
        const tgt = items[t]
        if (tgt.folder) {
            let apps = tgt.folder.apps
            if (!apps.includes(appId) || fromFolder === t) apps = apps.filter(a => a !== appId).concat([appId])
            return miniAt(cell.col, cell.row, apps.indexOf(appId), apps.length)
        }
        if (tgt.app === appId) return full
        return miniAt(cell.col, cell.row, 1, 2)
    }
    // an app of a folder let go nowhere: back to its small place in the tile
    function backInto(i, appId) {
        const it = items[i]
        if (!it || !it.folder) return { x: sw / 2, y: sh / 2, s: iconSize }
        const l = miniAt(placeOf(it).col, placeOf(it).row, Math.max(0, it.folder.apps.indexOf(appId)), it.folder.apps.length)
        l.x += (pageOf(it) - curPage) * sw
        return l
    }
    // small icons that have just landed: they are there at once (no pop)
    property var landed: []
    Timer { id: landedClear; interval: 500; onTriggered: root.landed = [] }

    function inRemoveZone(gx, gy) { return gy < top - 4 }
    readonly property bool carrying: DockApps.active && DockApps.moved && (DockApps.homeSource >= 0 || DockApps.folderSource !== null)
    readonly property bool removing: carrying || folderDrag.on

    // an app let go on a cell. source: the home item it comes from (or -1);
    // fromFolder: the folder it comes out of (or -1)
    function drop(appId, cell, source, fromFolder) {
        landed = [appId].concat(indexAt(cell.col, cell.row) >= 0 && items[indexAt(cell.col, cell.row)].app ? [items[indexAt(cell.col, cell.row)].app] : [])
        landedClear.restart()
        let list = items.slice()
        if (fromFolder >= 0) list = withoutApp(list, fromFolder, appId)
        const t = indexIn(list, cell.col, cell.row, cell.page || 0)
        if (source >= 0 && t === source) return
        if (t < 0) {
            if (source >= 0) list = moveTo(list, source, cell)
            else list.push(newItem(list, cell, { app: appId }))
        } else {
            const tgt = list[t]
            if (tgt.folder) {
                if (!tgt.folder.apps.includes(appId))
                    list[t] = Object.assign({}, tgt, { folder: { title: tgt.folder.title, apps: tgt.folder.apps.concat([appId]) } })
            } else if (tgt.app === appId) {
                if (source < 0 && fromFolder < 0) return     // the same app: nothing to do
            } else {
                list[t] = Object.assign({}, tgt, { folder: { title: "Carpeta", apps: [tgt.app, appId] } })
                delete list[t].app
            }
            if (source >= 0) list.splice(source, 1)
        }
        commit(list)
    }
    // a folder without one app; with one app left it becomes that app
    function withoutApp(list, i, appId) {
        const it = list[i]
        if (!it || !it.folder) return list
        const apps = it.folder.apps.filter(a => a !== appId)
        list = list.slice()
        if (apps.length >= 2) list[i] = Object.assign({}, it, { folder: { title: it.folder.title, apps: apps } })
        else if (apps.length === 1) { list[i] = Object.assign({}, it, { app: apps[0] }); delete list[i].folder }
        else list.splice(i, 1)
        return list
    }
    function removeAt(i) {
        if (i < 0 || i >= items.length) return
        const list = items.slice()
        list.splice(i, 1)
        if (opened === i) closeFolder()
        commit(list)
    }
    function folderRemove(i, appId) {
        const list = withoutApp(items, i, appId)
        if (!list[i] || !list[i].folder) closeFolder()
        commit(list)
    }
    function folderMove(i, appId, slot) {
        const it = items[i]
        if (!it || !it.folder) return
        const apps = it.folder.apps.filter(a => a !== appId)
        apps.splice(Math.max(0, Math.min(apps.length, slot)), 0, appId)
        const list = items.slice()
        list[i] = Object.assign({}, it, { folder: { title: it.folder.title, apps: apps } })
        commit(list)
    }
    // spot: where its icon is, fresh: another window (DockApps.raise)
    function launch(entry, spot, fresh) {
        if (!entry) return
        if (DockApps.raise(entry, spot, fresh)) return
        Status.joinWindows()
        if (entry.runInTerminal)
            Quickshell.execDetached({
                command: ["kitty", "--directory", entry.workingDirectory || Quickshell.env("HOME")].concat(entry.command),
                workingDirectory: entry.workingDirectory || Quickshell.env("HOME"),
            })
        else
            entry.execute()
    }

    // ── Stable rows ─────────────────────────────────────────────────────
    // Each home item has a uid; the grid and the folder tiles draw from
    // ListModels changed row by row (syncModel), so an icon keeps its
    // delegate when the lists change and can slide to its new place.
    function debugMinis() {
        const out = []
        for (let i = 0; i < homeRep.count; i++) { const c = homeRep.itemAt(i); if (c && c.isFolder) out.push(c.debugMinis()) }
        out.push("usable=" + usable + " grid=" + cols + "x" + rows + " page=" + curPage + "/" + pages + " scroll=" + scroll + " places=" + JSON.stringify(places))
        return out.join("\n")
    }
    function newUid() { return Date.now().toString(36) + Math.random().toString(36).slice(2, 7) }
    // After it, the model is exactly `keys`. A change made while it runs
    // (a binding woken by its own inserts) waits and is applied after;
    // repeated or leftover rows are removed at the end.
    property var _syncing: []
    // every model again from the lists as they are now (the tiles listen)
    signal resyncTiles()
    function _resyncAll() {
        syncModel(homeModel, items.map(it => it.uid))
        syncFolder()
        resyncTiles()
    }
    function syncModel(m, keys, role) {
        role = role || "key"
        if (_syncing.includes(m)) { console.log("HOME sync re-entered", role); Qt.callLater(_resyncAll); return }
        _syncing.push(m)
        try {
            for (let i = m.count - 1; i >= 0; i--)
                if (!keys.includes(m.get(i)[role])) m.remove(i)
            for (let k = 0; k < keys.length; k++) {
                let cur = -1
                for (let i = k; i < m.count; i++) if (m.get(i)[role] === keys[k]) { cur = i; break }
                if (cur < 0) { const o = {}; o[role] = keys[k]; m.insert(k, o) }
                else if (cur !== k) m.move(cur, k, 1)
            }
            while (m.count > keys.length) m.remove(m.count - 1)
            if (m.count !== keys.length) console.log("HOME sync mismatch", m.count, keys.length)
        } catch (e) {
            console.log("HOME sync error", e)
        } finally {
            _syncing = _syncing.filter(x => x !== m)
        }
    }
    ListModel { id: homeModel }
    onItemsChanged: syncModel(homeModel, items.map(it => it.uid))
    // the small icons of a folder tile: where the k-th of n goes (from the
    // tile's centre) and its size. 1: big; 2: side by side; 3: two and one;
    // 4: two by two; more: three by three, smaller (up to 9)
    function miniPlace(k, n) {
        if (n <= 1) return { x: 0, y: 0, s: 50 }
        if (n === 2) return { x: k === 0 ? -18 : 18, y: 0, s: 32 }
        if (n === 3) return k < 2 ? { x: k === 0 ? -18 : 18, y: -18, s: 32 } : { x: 0, y: 18, s: 32 }
        if (n === 4) return { x: k % 2 ? 18 : -18, y: k < 2 ? -18 : 18, s: 32 }
        if (k >= 9) return { x: 0, y: 0, s: 0 }
        return { x: (k % 3 - 1) * 23, y: (Math.floor(k / 3) - 1) * 23, s: 20 }
    }

    // ── Kept on disk ────────────────────────────────────────────────────
    function commit(list) {
        // no empty pages but the first; the one shown stays on screen
        const used = [0]
        for (const it of list) if (!used.includes(pageOf(it))) used.push(pageOf(it))
        used.sort((a, b) => a - b)
        if (used.some((p, k) => p !== k)) {
            list = list.map(it => Object.assign({}, it, { page: used.indexOf(pageOf(it)) }))
            const k = used.indexOf(curPage)
            if (k >= 0 && k !== curPage) { pageAnim.stop(); scroll += k - curPage; goPage(k) }
        }
        items = list
        clampPage()
        store.setText(JSON.stringify({ items: list }, null, 1) + "\n")
    }
    FileView {
        id: store
        path: Quickshell.env("HOME") + "/.local/state/nx769j-home.json"
        blockLoading: true
        printErrors: false
    }
    FileView {
        id: legacy
        path: Quickshell.env("HOME") + "/.local/state/nx769j-home-folder.json"
        blockLoading: true
        printErrors: false
    }
    Component.onCompleted: {
        DockApps.home = root
        try {
            const o = JSON.parse(store.text())
            if (Array.isArray(o.items)) {
                items = o.items.filter(it => it && (typeof it.app === "string" || it.folder || (it.widget && Array.isArray(it.widget.symbols))))
                               .map(it => it.uid ? it : Object.assign({ uid: newUid() }, it))
                return
            }
        } catch (err) {}
        // first time: the old folder, in the cell nearest its place
        let title = "Comunicación", apps = ["nx769j-contactos", "sm.puri.Chatty", "org.gnome.Calls"], c = { col: 0, row: 0 }
        try {
            const o = JSON.parse(legacy.text())
            if (typeof o.title === "string") title = o.title
            if (Array.isArray(o.apps)) apps = o.apps
            if (typeof o.x === "number" && typeof o.y === "number") {
                c = { col: Math.max(0, Math.min(cols - 1, Math.floor((o.x + 36 - marginX) / cellW))),
                      row: Math.max(0, Math.min(rows - 1, Math.floor((o.y - top) / cellH + 0.5))) }
            }
        } catch (err) {}
        commit([{ uid: newUid(), col: c.col, row: c.row, folder: { title: title, apps: apps } }])
    }
    Component.onDestruction: if (DockApps.home === root) DockApps.home = null

    // ── An open folder ──────────────────────────────────────────────────
    property int opened: -1
    property int shownFolder: -1                 // stays while it closes, and while one of its apps is carried
    readonly property var folderItem: shownFolder >= 0 && shownFolder < items.length ? items[shownFolder] : null
    readonly property var folderEntries: {
        DesktopEntries.applications.values.length
        return folderItem && folderItem.folder ? folderItem.folder.apps.map(id => DesktopEntries.byId(id)).filter(e => e) : []
    }
    // the open folder's apps as a ListModel, changed row by row (moved,
    // removed, inserted) so each icon keeps its delegate and can slide
    ListModel { id: folderModel }
    function syncFolder() { syncModel(folderModel, folderEntries.map(e => e.id), "appId") }
    onFolderEntriesChanged: syncFolder()
    property real progress: 0                    // 0 closed .. 1 open
    function openFolder(i) { menu = null; opened = i; shownFolder = i; closeAnim.stop(); openAnim.restart() }
    function closeFolder() { opened = -1; menu = null; openAnim.stop(); closeAnim.restart() }
    NumberAnimation { id: openAnim; target: root; property: "progress"; to: 1
                      duration: Theme.animMorph; easing.type: Easing.OutBack; easing.overshoot: 1.1 }
    NumberAnimation { id: closeAnim; target: root; property: "progress"; to: 0
                      duration: Theme.animShrink; easing.type: Easing.InOutCubic
                      onFinished: root.release() }
    function release() { if (opened < 0 && !(DockApps.active && DockApps.folderSource)) shownFolder = -1 }

    // the open folder's card and its cells (screen coordinates)
    readonly property int fn: folderEntries.length
    // An app of a folder carried out of the open folder's card leaves it at
    // once, to the eye: the folder (open or its tile) is drawn without it,
    // though it stays in it until let go somewhere else.
    readonly property string carriedOut: DockApps.active && DockApps.moved && DockApps.folderSource !== null
                                         && !insideCard(DockApps.x, DockApps.y) ? DockApps.folderSource.app : ""
    readonly property int carriedOutFolder: carriedOut !== "" ? DockApps.folderSource.index : -1
    readonly property int fnv: fn - (carriedOut !== "" && carriedOutFolder === shownFolder ? 1 : 0)
    readonly property int fcolsMax: wide ? 5 : 3
    readonly property int fcols: Math.min(fcolsMax, Math.max(1, fnv))
    readonly property int fcell: 104
    readonly property int frowH: 126
    readonly property real cardW: fcols * fcell + 36
    readonly property real cardH: Math.max(1, Math.ceil(fnv / fcols)) * frowH + 32
    // the card with all its apps (where a carried one can go back in)
    readonly property int fcolsAll: Math.min(fcolsMax, Math.max(1, fn))
    readonly property real cardWAll: fcolsAll * fcell + 36
    readonly property real cardHAll: Math.max(1, Math.ceil(fn / fcolsAll)) * frowH + 32
    // The open folder unfolds where its tile is: centred on it, kept on the
    // screen (room for the title above, the dock below)
    readonly property point folderFrom: folderItem ? cellCentre(placeOf(folderItem)) : Qt.point(sw / 2, sh / 2)
    function cardLeft(w) { return Math.max(12, Math.min(sw - w - 12, folderFrom.x - w / 2)) }
    function cardTop(h)  { return Math.max(Theme.barHeight + 56, Math.min(sh - Theme.navHeight - 16 - h, folderFrom.y - h / 2)) }
    readonly property real cardXAll: cardLeft(cardWAll)
    readonly property real cardYAll: cardTop(cardHAll)
    readonly property real cardX: cardLeft(cardW)
    readonly property real cardY: cardTop(cardH)
    function slotCentre(k) {
        return Qt.point(cardX + 18 + (k % fcols) * fcell + fcell / 2,
                        cardY + 16 + Math.floor(k / fcols) * frowH + 14 + Theme.homeIcon / 2)
    }
    // for DockApps.qml: an app of the open folder carried
    function insideCard(gx, gy) {
        return opened >= 0 && gx >= cardXAll - 10 && gx <= cardXAll + cardWAll + 10 && gy >= cardYAll - 10 && gy <= cardYAll + cardHAll + 10
    }
    function folderSlotAt(gx, gy) {
        const c = Math.max(0, Math.min(fcolsAll - 1, Math.floor((gx - cardXAll - 18) / fcell)))
        const r = Math.max(0, Math.floor((gy - cardYAll - 16) / frowH))
        return Math.min(fn - 1, r * fcolsAll + c)
    }
    function folderSlotCentre(k) { return slotCentre(k) }
    function leaveFolder() { if (opened >= 0) closeFolder() }
    function dragDone() { release(); clampPage() }

    // ── The long press menu, and the app's info ─────────────────────────
    // menu: { index, app, x, y } (x, y: the top centre of the pressed icon;
    // index: the home item, or the folder the app is in when inFolder)
    property var menu: null
    property var info: null                      // a desktop entry
    onWideChanged: menu = null                   // turned: its icon is somewhere else
    readonly property bool dragMoved: DockApps.active && DockApps.moved
    onDragMovedChanged: if (dragMoved) menu = null
    function menuRemove() {
        const m = menu
        menu = null
        if (!m) return
        if (m.inFolder) folderRemove(m.index, m.app)
        else removeAt(m.index)
    }

    // A folder being moved (apps are carried by DockApps.qml)
    QtObject {
        id: folderDrag
        property bool on: false
        property int index: -1
        property real x: 0
        property real y: 0
        property var cell: null
        property real gx: 0                      // a widget: the finger in it
        property real gy: 0
    }

    // ── The home layer ──────────────────────────────────────────────────
    PanelWindow {
        id: home
        screen: root.screen
        anchors { top: true; bottom: true; left: true; right: true }
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Bottom
        WlrLayershell.namespace: "nx769j-home"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        TouchLog { name: "nx769j-home" }
        mask: Region { item: root.usable ? whole : nothing }
        onWidthChanged: if (width > 0) root.sw = width
        onHeightChanged: if (height > 0) root.sh = height

        // coming in after minimising (Minimise.qml): from a little further away
        Binding { target: home.contentItem; property: "scale"; value: 0.9 + 0.1 * DockApps.reveal }
        Binding { target: home.contentItem; property: "opacity"; value: Math.min(1, DockApps.reveal * 1.6) }
        Item { id: whole; anchors.fill: parent }
        Item { id: nothing; width: 0; height: 0 }

        // "Quitar": shown while something of the home screen is carried
        Rectangle {
            id: removeZone
            x: root.marginX; y: Theme.barHeight + 4
            width: parent.width - root.marginX - 12; height: root.top - Theme.barHeight - 12
            radius: Theme.r(height / 2)
            readonly property bool hot: (root.carrying && root.inRemoveZone(DockApps.x, DockApps.y))
                                      || (folderDrag.on && root.inRemoveZone(folderDrag.x, folderDrag.y))
            color: hot ? Theme.pick("#ff3b30", Theme.neoOrange) : Theme.pick("#000000", Theme.white)
            border.width: Theme.line(0); border.color: Theme.ink
            opacity: root.removing ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Theme.animFast } }
            Row {
                anchors.centerIn: parent
                spacing: 8
                Icon { text: "close"; font.pixelSize: 20; color: Theme.onWall }
                Label { text: "Quitar"; font.pixelSize: 15; color: Theme.onWall }
            }
        }

        // the cell an icon would land in
        Rectangle {
            readonly property var c: folderDrag.on ? folderDrag.cell : DockApps.homeCell
            readonly property bool free: c !== null && (big || root.indexAt(c.col, c.row) < 0)
            visible: c !== null && free
            readonly property var s: folderDrag.on ? root.span(root.items[folderDrag.index]) : root.single
            readonly property bool big: s.w * s.h > 1
            width: big ? s.w * root.cellW - 16 : root.tileSize + 12; height: big ? s.h * root.cellH - 14 : width
            x: c ? (big ? root.marginX + c.col * root.cellW + 8 : root.centreOf(c.col, c.row).x - width / 2) : 0
            y: c ? (big ? root.top + c.row * root.cellH + 7 : root.centreOf(c.col, c.row).y - height / 2) : 0
            radius: Theme.r(big ? 26 : 22)
            color: Theme.pick("#33ffffff", "#5500ffff")
            border.width: Theme.line(0); border.color: Theme.ink
        }

        // which page: dots over the dock (on its side: right of it)
        Row {
            id: dots
            readonly property int n: Math.max(root.pages, root.curPage + 1)
            spacing: 8
            x: root.wide ? parent.width - width - 28 : (parent.width - width) / 2
            y: parent.height - Theme.navHeight - Theme.dockMargin - Theme.dockHeight + (root.wide ? (Theme.dockHeight - height) / 2 : -20)
            opacity: n > 1 ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Theme.animNormal } }
            Repeater {
                model: dots.n
                Rectangle {
                    required property int index
                    readonly property real near: Math.max(0, 1 - Math.abs(index - root.scroll))
                    width: 7 + 11 * near; height: 7
                    radius: Theme.r(3.5)
                    color: Theme.onWall
                    opacity: 0.45 + 0.55 * near
                }
            }
        }
        // something carried at an edge: that side lights up, the page is about to change
        Rectangle {
            property int side: 1
            readonly property int now: root.edgeSide
            onNowChanged: if (now !== 0) side = now
            x: side > 0 ? parent.width - width : 0
            y: root.top; width: 7; height: root.rows * root.cellH
            radius: Theme.r(3.5)
            color: Theme.onWall
            opacity: now !== 0 ? 0.6 : 0
            Behavior on opacity { NumberAnimation { duration: Theme.animNormal } }
        }

        // an empty place: a long press, a widget there; a swipe up, the app
        // drawer; down, the quick settings; both follow the finger
        // (AppDrawer.qml, QuickPanel.qml); sideways, the other pages
        MouseArea {
            id: empty
            anchors.fill: parent
            pressAndHoldInterval: 500
            readonly property int pullStart: 12     // px up or down before it is a swipe
            property point from
            property var pulling: null              // what the swipe moves: drawer or panel
            property bool spent: false              // held: not a swipe any more
            function finish() { pageSwipe.end(); const p = pulling; pulling = null; if (p) p.dragEnd() }
            onPressed: m => { from = Qt.point(m.x, m.y); pulling = null; spent = false }
            onPositionChanged: m => {
                if (pageSwipe.on) { pageSwipe.move(m.x); return }
                const dx = Math.abs(m.x - from.x), up = from.y - m.y
                if (!pulling && !spent) {
                    if (up > pullStart && up > dx) { pulling = root.drawer; pulling.dragStart(Math.max(1, Math.min(2.5, root.sh / Math.max(1, from.y - Theme.barHeight)))) }
                    else if (-up > pullStart && -up > dx) { pulling = root.panel; pulling.dragStart() }
                    else if (dx > pullStart) { pageSwipe.begin(m.x); return }
                }
                if (pulling === root.drawer) pulling.dragMove(up - pullStart)
                else if (pulling) pulling.dragMove(-up - pullStart)      // px down
            }
            onReleased: finish()
            onCanceled: finish()
            onPressAndHold: m => { if (pulling || pageSwipe.on) return; spent = true; const c = root.cellAt(m.x, m.y); if (c) root.newWidget(c) }
        }

        Repeater {
            id: homeRep
            model: homeModel
            Item {
                id: cell
                // debug (qs ipc call home debug): what the tile should show / shows
                function debugMinis() {
                    const shown = []
                    for (let i = 0; i < minis.count; i++) shown.push(minis.get(i).key)
                    const drawn = []
                    for (let i = 0; i < miniRep.count; i++) { const d = miniRep.itemAt(i); drawn.push(d ? d.key + "@" + d.index + ":" + d.iconName : "-") }
                    return index + " " + key + " ids=" + miniIds.join(",") + " model=" + shown.join(",") + " drawn=" + drawn.join(",")
                }
                required property string key
                required property int index
                readonly property var modelData: {
                    const it = root.items[index]
                    return it && it.uid === key ? it : (root.items.find(x => x.uid === key) || { uid: "", col: 0, row: 0, app: "" })
                }
                readonly property bool isFolder: !!modelData.folder
                readonly property bool isWidget: !!modelData.widget
                readonly property var s: root.span(modelData)
                readonly property var entry: {
                    DesktopEntries.applications.values.length
                    return isFolder || isWidget ? null : DesktopEntries.byId(modelData.app)
                }
                // an app carried over this folder: shown in it already, faint;
                // the others make room for it
                readonly property string incoming: isFolder && target && DockApps.active && DockApps.moved
                                                   && !(DockApps.folderSource && DockApps.folderSource.index === index)
                                                   && !modelData.folder.apps.includes(DockApps.appId) ? DockApps.appId : ""
                readonly property var miniIds: {
                    DesktopEntries.applications.values.length
                    if (!isFolder) return []
                    const out = root.carriedOutFolder === index ? root.carriedOut : ""
                    const ids = modelData.folder.apps.filter(id => id !== out && DesktopEntries.byId(id))
                    return incoming !== "" ? ids.concat([incoming]) : ids
                }
                function resync() { root.syncModel(minis, miniIds) }
                Connections { target: root; function onResyncTiles() { cell.resync() } }
                onMiniIdsChanged: Qt.callLater(resync)
                Component.onCompleted: resync()
                ListModel { id: minis }
                readonly property var place: root.placeOf(modelData)
                readonly property point c: root.centreOf(place.col, place.row)      // in its page
                readonly property real off: (place.page - root.scroll) * root.sw    // its page, from the screen
                // something carried is over this one: it grows to take it
                readonly property bool target: {
                    const h = folderDrag.on ? null : DockApps.homeCell
                    return h !== null && h.page === place.page && h.col === place.col && h.row === place.row
                           && DockApps.homeSource !== index
                }
                readonly property bool carried: (DockApps.active && DockApps.moved && DockApps.homeSource === index)
                                              || (folderDrag.on && folderDrag.index === index)
                // the open folder grows out of this tile: hidden meanwhile
                readonly property bool outOfTile: isFolder && root.shownFolder === index && root.progress > 0.01
                visible: isFolder || isWidget || entry !== null
                width: s.w * root.cellW; height: s.h * root.cellH
                // a widget goes itself under the finger
                readonly property bool flying: isWidget && carried
                property real inPage: flying ? folderDrag.x - folderDrag.gx - off : c.x - root.cellW / 2
                x: inPage + off
                y: flying ? folderDrag.y - folderDrag.gy : c.y - root.tileSize / 2 - 10
                z: flying ? 1 : 0
                Behavior on inPage { enabled: cell.isWidget && !cell.flying; NumberAnimation { duration: Theme.animNormal; easing.type: Easing.OutCubic } }
                Behavior on y { enabled: cell.isWidget && !cell.flying; NumberAnimation { duration: Theme.animNormal; easing.type: Easing.OutCubic } }
                opacity: carried && !isWidget ? 0.25 : 1

                Loader {
                    id: widgetLoader
                    active: cell.isWidget
                    x: 8; y: 7
                    width: parent.width - 16; height: parent.height - 14
                    readonly property bool music: cell.isWidget && cell.modelData.widget.type === "music"
                    sourceComponent: music ? musicWidget : priceWidget
                    Component { id: priceWidget; CryptoWidget { spec: cell.modelData.widget || ({ type: "coin", symbols: [] }) } }
                    Component { id: musicWidget; MusicWidget { down: tap.pressed && !tap.held && !tap.swiped ? Qt.point(tap.mouseX - 8, tap.mouseY - 7) : Qt.point(-1, -1) } }
                    scale: cell.flying ? 1.04 : tap.pressed && !tap.swiped && !music ? 0.97 : 1
                    Behavior on scale { NumberAnimation { duration: Theme.animFast; easing.type: Easing.OutCubic } }
                }

                // an app
                AppIcon {
                    visible: !cell.isFolder && !cell.isWidget
                    opacity: DockApps.arrivingHome && DockApps.arriving.includes(cell.modelData.app) ? 0 : 1     // Minimise.qml
                    x: (parent.width - width) / 2
                    y: 10 + (root.tileSize - width) / 2
                    implicitWidth: root.iconSize
                    icon: cell.entry ? cell.entry.icon : ""
                    scale: cell.target ? 1.15 : tap.pressed && !tap.swiped ? 0.9 : 1
                    Behavior on scale { NumberAnimation { duration: Theme.animFast; easing.type: Easing.OutCubic } }
                }
                // a folder: as the dock and the island
                Rectangle {
                    id: tile
                    visible: cell.isFolder
                    x: (parent.width - width) / 2; y: 10
                    width: root.tileSize; height: width
                    radius: Theme.r(width * 0.2237)
                    color: cell.target ? (Theme.name === "negro" ? Qt.lighter(Theme.frost, 1.6) : Theme.pick("#26262a", Theme.mint)) : root.folderBack
                    border.width: root.folderLine; border.color: root.folderEdge
                    opacity: cell.outOfTile ? 0 : 1
                    scale: cell.target ? 1.15 : tap.pressed && !tap.swiped ? 0.92 : 1
                    Behavior on scale { NumberAnimation { duration: Theme.animFast; easing.type: Easing.OutCubic } }
                    HardShadow { off: 4 }
                    Repeater {
                        id: miniRep
                        model: minis
                        Item {
                            id: mi
                            readonly property string iconName: miIcon.icon
                            required property string key
                            required property int index
                            readonly property var place: root.miniPlace(index, cell.miniIds.length)
                            // springs: the others slide and shrink to make room, and back
                            property real px: place.x
                            property real py: place.y
                            property real ps: place.s
                            Behavior on px { SpringAnimation { spring: 3.2; damping: 0.36; epsilon: 0.2 } }
                            Behavior on py { SpringAnimation { spring: 3.2; damping: 0.36; epsilon: 0.2 } }
                            Behavior on ps { SpringAnimation { spring: 3.2; damping: 0.36; epsilon: 0.2 } }
                            // pops in when it arrives; one that has just landed is there at once
                            property real born: 0
                            NumberAnimation { id: bornAnim; target: mi; property: "born"; to: 1; duration: 260; easing.type: Easing.OutBack }
                            Component.onCompleted: { if (root.landed.includes(key)) born = 1; else bornAnim.start() }
                            x: tile.width / 2 + px - root.miniIcon / 2
                            y: tile.height / 2 + py - root.miniIcon / 2
                            width: root.miniIcon; height: width
                            AppIcon {
                                id: miIcon
                                anchors.fill: parent
                                implicitWidth: root.miniIcon
                                icon: {
                                    DesktopEntries.applications.values.length
                                    const e = DesktopEntries.byId(mi.key)
                                    return e ? e.icon : ""
                                }
                                scale: mi.ps / root.miniIcon * mi.born
                                opacity: mi.key === cell.incoming ? 0.55 : 1
                            }
                        }
                    }
                }
                Label {
                    visible: !cell.isWidget
                    anchors { top: parent.top; topMargin: 10 + root.tileSize + 7; horizontalCenter: parent.horizontalCenter }
                    width: parent.width - 8
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideRight
                    text: cell.isFolder ? cell.modelData.folder.title : (cell.entry ? cell.entry.name : "")
                    font.pixelSize: 11
                    color: Theme.onWall
                    style: Theme.neo ? Text.Normal : Text.Raised
                    styleColor: "#99000000"
                    opacity: cell.outOfTile ? 0 : 1
                }

                MouseArea {
                    id: tap
                    x: cell.isWidget ? 0 : (parent.width - root.tileSize) / 2 - 10
                    width: cell.isWidget ? parent.width : root.tileSize + 20; height: parent.height
                    property bool held: false
                    property point p0
                    property point start                 // where the finger came down
                    property bool swiped: false          // it went sideways: changing page
                    onPressed: m => { start = mapToItem(null, m.x, m.y); swiped = false }
                    pressAndHoldInterval: 380
                    preventStealing: held
                    onPressAndHold: m => {
                        if (swiped) return
                        const p = mapToItem(null, m.x, m.y)
                        held = true
                        if (cell.isWidget) {
                            p0 = p
                            folderDrag.gx = p.x - cell.x; folderDrag.gy = p.y - cell.y
                            root.menu = { index: cell.index, app: "", widget: true, music: widgetLoader.music, inFolder: false,
                                          x: cell.x + cell.width / 2, y: cell.y + 7, h: cell.height - 14 }
                        } else if (cell.isFolder) {
                            folderDrag.index = cell.index; folderDrag.x = p.x; folderDrag.y = p.y
                            folderDrag.cell = null; folderDrag.on = true
                        } else {
                            root.menu = { index: cell.index, app: cell.modelData.app, inFolder: false,
                                          x: cell.c.x, y: cell.c.y - root.iconSize / 2 }
                            DockApps.homeSource = cell.index
                            DockApps.begin(cell.modelData.app, null, p.x, p.y)
                        }
                    }
                    onPositionChanged: m => {
                        if (!held) {
                            const q = mapToItem(null, m.x, m.y), dx = Math.abs(q.x - start.x)
                            if (!swiped && dx > 14 && dx > Math.abs(q.y - start.y)) { swiped = true; pageSwipe.begin(q.x) }
                            if (swiped) pageSwipe.move(q.x)
                            return
                        }
                        const p = mapToItem(null, m.x, m.y)
                        if (cell.isWidget) {
                            if (!folderDrag.on && Math.hypot(p.x - p0.x, p.y - p0.y) < 10) return
                            root.menu = null
                            folderDrag.x = p.x; folderDrag.y = p.y
                            folderDrag.index = cell.index; folderDrag.on = true
                            folderDrag.cell = root.carriedCell()
                        } else if (cell.isFolder) {
                            folderDrag.x = p.x; folderDrag.y = p.y
                            folderDrag.cell = root.carriedCell()
                        } else DockApps.move(p.x, p.y)
                    }
                    onReleased: {
                        if (!held) { if (swiped) pageSwipe.end(); return }
                        held = false
                        if (cell.isWidget && !folderDrag.on) return       // the menu stays
                        if (cell.isFolder || cell.isWidget) {
                            const i = folderDrag.index, c = folderDrag.cell
                            const out = root.inRemoveZone(folderDrag.x, folderDrag.y)
                            // moved first: a widget then slides from the finger to its cell
                            if (!out && c) root.commit(root.moveTo(root.items.slice(), i, c))
                            folderDrag.on = false; folderDrag.cell = null
                            root.clampPage()
                            if (out) root.removeAt(i)
                        } else DockApps.end()
                    }
                    onCanceled: {
                        if (!held) { if (swiped) pageSwipe.end(); return }
                        held = false
                        if (cell.isFolder || cell.isWidget) { folderDrag.on = false; folderDrag.cell = null; root.clampPage() }
                        else DockApps.cancel()
                    }
                    onClicked: m => {
                        if (held || swiped) return
                        if (cell.isWidget && widgetLoader.music) widgetLoader.item.tapped(m.x - 8, m.y - 7)
                        else if (cell.isWidget) Crypto.open(widgetLoader.item ? widgetLoader.item.symbolAt(m.x - 8, m.y - 7) : "")
                        else if (cell.isFolder) root.openFolder(cell.index)
                        else {
                            const at = root.centreOf(root.placeOf(cell.modelData).col, root.placeOf(cell.modelData).row)
                            root.launch(cell.entry, { x: at.x, y: at.y, s: root.iconSize, home: true })
                        }
                    }
                }
            }
        }

        // the folder under the finger while it moves
        Rectangle {
            visible: folderDrag.on && !(root.items[folderDrag.index] || {}).widget
            width: root.tileSize; height: width
            x: folderDrag.x - width / 2; y: folderDrag.y - height / 2
            scale: 1.12
            radius: Theme.r(width * 0.2237)
            color: root.folderBack
            border.width: root.folderLine; border.color: root.folderEdge
            HardShadow { off: 4 }
            Grid {
                anchors.centerIn: parent
                columns: 2
                spacing: 4
                Repeater {
                    model: {
                        DesktopEntries.applications.values.length
                        const it = folderDrag.on ? root.items[folderDrag.index] : null
                        return it && it.folder ? it.folder.apps.map(id => DesktopEntries.byId(id)).filter(e => e).slice(0, 4) : []
                    }
                    AppIcon {
                        required property var modelData
                        implicitWidth: root.miniIcon
                        icon: modelData.icon
                    }
                }
            }
        }
    }

    // ── Over the bars and the dock: the open folder, the menu, the info ─
    PanelWindow {
        id: big
        screen: root.screen
        visible: root.shownFolder >= 0 || root.menu !== null || root.info !== null
        anchors { top: true; bottom: true; left: true; right: true }
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "nx769j-home-folder-open"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        TouchLog { name: "nx769j-home-folder-open" }

        readonly property real p: root.progress
        readonly property real pc: Math.max(0, Math.min(1, p))
        // the tile it comes out of
        readonly property point from: root.folderFrom
        readonly property bool folderSeen: root.shownFolder >= 0 && p > 0.01
        // open and still: moves from here on are animated
        readonly property bool settled: root.opened >= 0 && !openAnim.running && !closeAnim.running
        // the icons slide to a new place: open, and while closing (not while opening)
        readonly property bool sliding: root.shownFolder >= 0 && !openAnim.running
        // an app of this folder carried: which, where it was, where it would go
        readonly property string carriedId: DockApps.active && DockApps.moved && DockApps.folderSource !== null
                                            && DockApps.folderSource.index === root.shownFolder ? DockApps.folderSource.app : ""
        readonly property int carriedAt: {
            if (carriedId === "") return -1
            for (let i = 0; i < folderModel.count; i++) if (folderModel.get(i).appId === carriedId) return i
            return -1
        }
        readonly property int hover: carriedId !== "" && root.insideCard(DockApps.x, DockApps.y)
                                     ? root.folderSlotAt(DockApps.x, DockApps.y) : -1

        // the screen behind, dimmed (folder, info); a tap closes what is on top
        Rectangle {
            anchors.fill: parent
            color: Theme.pick("#000000", Theme.white)
            opacity: Math.max(big.pc, root.info ? 1 : 0) * Theme.pick(0.55, 0.35)
            MouseArea {
                anchors.fill: parent
                onClicked: {
                    if (root.info) root.info = null
                    else if (root.menu) root.menu = null
                    else root.closeFolder()
                }
            }
        }

        Label {
            x: (parent.width - width) / 2
            y: root.cardY - 18 - height
            text: root.folderItem && root.folderItem.folder ? root.folderItem.folder.title : ""
            font.pixelSize: 24
            font.weight: Font.DemiBold
            color: Theme.onWall
            opacity: root.opened >= 0 ? Math.max(0, (big.pc - 0.4) / 0.6) : 0
        }

        // the card grows from the tile
        Rectangle {
            id: card
            width: root.cardW; height: root.cardH
            Behavior on width  { enabled: big.sliding; SpringAnimation { spring: 3.2; damping: 0.36; epsilon: 0.2 } }
            Behavior on height { enabled: big.sliding; SpringAnimation { spring: 3.2; damping: 0.36; epsilon: 0.2 } }
            x: big.from.x + (root.cardX + root.cardW / 2 - big.from.x) * big.p - width / 2
            y: big.from.y + (root.cardY + root.cardH / 2 - big.from.y) * big.p - height / 2
            scale: root.tileSize / width + (1 - root.tileSize / width) * big.p
            opacity: big.folderSeen ? 1 : 0
            radius: Theme.r(34)
            color: Theme.name === "negro" ? Theme.frost : Theme.pick("#000000", Theme.white)
            border.width: root.folderLine; border.color: root.folderEdge
            HardShadow { off: 6 }
            MouseArea { anchors.fill: parent; enabled: big.folderSeen; onClicked: root.menu = null }
        }

        // the icons fly from their small place in the tile to the card,
        // growing (and back, shrinking); past the 4th they come out of the
        // tile's middle. Open, they slide to a new place when the order
        // changes: one carried inside the folder (the others make room
        // where it would go), taken out (they close the gap), let go.
        Repeater {
            model: folderModel
            Item {
                id: fi
                required property string appId
                required property int index
                readonly property var entry: {
                    DesktopEntries.applications.values.length
                    return DesktopEntries.byId(appId)
                }
                // its place: where it is in the folder, give or take the one carried
                readonly property bool carried: big.carriedId === appId
                readonly property int vslot: {
                    if (carried) return big.hover >= 0 ? big.hover : index
                    let j = index - (big.carriedAt >= 0 && big.carriedAt < index ? 1 : 0)
                    if (big.hover >= 0 && j >= big.hover) j++
                    return j
                }
                property real ex: root.slotCentre(vslot).x
                property real ey: root.slotCentre(vslot).y
                // a spring: it can change its mind half way, without a jolt
                Behavior on ex { enabled: big.sliding; SpringAnimation { spring: 3.2; damping: 0.36; epsilon: 0.2 } }
                Behavior on ey { enabled: big.sliding; SpringAnimation { spring: 3.2; damping: 0.36; epsilon: 0.2 } }
                // its small place in the tile (the one carried out is not there)
                readonly property var place: root.miniPlace(vslot, root.fnv)
                readonly property real sx: big.from.x + place.x
                readonly property real sy: big.from.y + place.y
                readonly property real s0: place.s / Theme.homeIcon
                // a little later each, so they pop one after another
                readonly property real q: Math.max(0, Math.min(1.15, (big.p - index * 0.04) / (1 - Math.min(index, 8) * 0.04)))
                x: sx + (ex - sx) * q - root.fcell / 2
                y: sy + (ey - sy) * q - 14 - Theme.homeIcon / 2
                width: root.fcell; height: root.frowH
                visible: entry !== null

                AppIcon {
                    x: (parent.width - width) / 2; y: 14
                    implicitWidth: Theme.homeIcon
                    icon: fi.entry ? fi.entry.icon : ""
                    scale: (fi.s0 + (1 - fi.s0) * fi.q) * (press.pressed && !press.held ? 0.88 : 1)
                    opacity: !big.folderSeen ? 0 : fi.carried ? 0 : 1
                }
                Label {
                    x: 3; y: 14 + Theme.homeIcon + 8
                    width: parent.width - 6
                    horizontalAlignment: Text.AlignHCenter
                    text: fi.entry ? fi.entry.name : ""
                    font.pixelSize: 12
                    elide: Text.ElideRight
                    color: Theme.pick("#ffffff", Theme.ink)
                    opacity: root.opened >= 0 && !fi.carried ? Math.max(0, (big.pc - 0.6) / 0.4) : 0
                }
                MouseArea {
                    id: press
                    anchors.fill: parent
                    enabled: root.opened >= 0 || held
                    property bool held: false
                    pressAndHoldInterval: 380
                    preventStealing: held
                    onPressAndHold: m => {
                        const p = mapToItem(null, m.x, m.y)
                        held = true
                        root.menu = { index: root.shownFolder, app: fi.appId, inFolder: true,
                                      x: fi.ex, y: fi.ey - Theme.homeIcon / 2 }
                        DockApps.folderSource = { index: root.shownFolder, app: fi.appId }
                        DockApps.begin(fi.appId, null, p.x, p.y)
                    }
                    onPositionChanged: m => {
                        if (!held) return
                        const p = mapToItem(null, m.x, m.y)
                        DockApps.move(p.x, p.y)
                    }
                    onReleased: { if (held) { held = false; DockApps.end() } }
                    onCanceled: { if (held) { held = false; DockApps.cancel() } }
                    onClicked: {
                        if (held) return
                        if (root.menu) { root.menu = null; return }
                        root.launch(fi.entry, { x: fi.ex, y: fi.ey, s: Theme.homeIcon })
                        root.closeFolder()
                    }
                }
            }
        }

        // the long press menu, above the icon (below it when there is no room)
        Rectangle {
            id: menuBox
            readonly property var m: root.menu
            visible: m !== null
            width: 210
            height: menuCol.height + 12
            readonly property bool above: m ? m.y - height - 12 > Theme.barHeight : true
            x: m ? Math.max(10, Math.min(parent.width - width - 10, m.x - width / 2)) : 0
            y: m ? (above ? m.y - height - 12 : m.y + (m.h ? m.h + 12 : Theme.homeIcon + 30)) : 0
            radius: Theme.r(18)
            color: Theme.pick("#1c1c1e", Theme.white)
            border.width: Theme.line(1); border.color: Theme.edge("#33ffffff")
            HardShadow { off: 4 }
            scale: visible ? 1 : 0.8
            Behavior on scale { NumberAnimation { duration: Theme.animFast; easing.type: Easing.OutCubic } }
            MouseArea { anchors.fill: parent }       // between the rows: nothing

            Column {
                id: menuCol
                x: 6; y: 6
                width: parent.width - 12
                Repeater {
                    model: menuBox.m && menuBox.m.widget ? [
                        { icon: "edit", text: "Editar", act: "edit" },
                        { icon: "close", text: "Quitar", act: "remove" },
                    ].slice(menuBox.m.music ? 1 : 0) : (menuBox.m && ["hyperv-nativa", "lemon"].includes(menuBox.m.app) ? [{ icon: "widgets", text: "Añadir widget", act: "widget" }] : []).concat([
                        { icon: "info", text: "Info de la app", act: "info" },
                        { icon: "close", text: menuBox.m && menuBox.m.inFolder ? "Quitar de la carpeta" : "Quitar", act: "remove" },
                    ])
                    Rectangle {
                        id: row
                        required property var modelData
                        width: menuCol.width; height: 46
                        radius: Theme.r(12)
                        color: rowTap.pressed ? Theme.qsRowPress : "transparent"
                        Row {
                            anchors { left: parent.left; leftMargin: 12; verticalCenter: parent.verticalCenter }
                            spacing: 12
                            Icon { text: row.modelData.icon; font.pixelSize: 20; color: Theme.qsRowInk }
                            Label { text: row.modelData.text; font.pixelSize: 15; color: Theme.qsRowInk }
                        }
                        MouseArea {
                            id: rowTap
                            anchors.fill: parent
                            onClicked: {
                                const m = root.menu
                                if (row.modelData.act === "edit") root.editWidget(m.index)
                                else if (row.modelData.act === "widget") root.newWidget(m.inFolder ? null : root.placeOf(root.items[m.index]), m.app === "lemon" ? "music" : "coin")
                                else if (row.modelData.act === "info") {
                                    root.info = DesktopEntries.byId(root.menu.app)
                                    root.menu = null
                                } else root.menuRemove()
                            }
                        }
                    }
                }
            }
        }

        // the app's info
        Rectangle {
            id: infoBox
            readonly property var e: root.info
            visible: e !== null
            width: Math.min(parent.width - 48, 520)
            height: infoCol.height + 40
            anchors.centerIn: parent
            radius: Theme.r(28)
            color: Theme.pick("#000000", Theme.white)
            border.width: Theme.line(1); border.color: Theme.edge("#33ffffff")
            HardShadow { off: 6 }
            MouseArea { anchors.fill: parent }

            Column {
                id: infoCol
                x: 20; y: 20
                width: parent.width - 40
                spacing: 14
                Row {
                    spacing: 16
                    AppIcon { implicitWidth: 64; icon: infoBox.e ? infoBox.e.icon : "" }
                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        width: infoCol.width - 80
                        spacing: 4
                        Label { width: parent.width; text: infoBox.e ? infoBox.e.name : ""; font.pixelSize: 20
                                font.weight: Font.DemiBold; elide: Text.ElideRight; color: Theme.pick("#ffffff", Theme.ink) }
                        Label { width: parent.width; wrapMode: Text.Wrap; font.pixelSize: 13; color: Theme.qsRowInkDim
                                text: infoBox.e ? (infoBox.e.comment || infoBox.e.genericName || "") : "" }
                    }
                }
                Repeater {
                    model: {
                        const e = infoBox.e
                        if (!e) return []
                        const kind = e.id.startsWith("droidloom-") ? "App de Android (Droidloom)"
                                   : e.runInTerminal ? "App de terminal" : "App de Linux"
                        return [
                            { k: "Tipo", v: kind },
                            { k: "Identificador", v: e.id },
                            { k: "Orden", v: e.execString || (e.command ? e.command.join(" ") : "") },
                            { k: "Categorías", v: (e.categories || []).join(", ") },
                        ].filter(r => r.v)
                    }
                    Column {
                        required property var modelData
                        width: infoCol.width
                        spacing: 2
                        Label { text: modelData.k; font.pixelSize: 11; color: Theme.qsMuted }
                        Label { width: parent.width; text: modelData.v; font.pixelSize: 13; wrapMode: Text.WrapAnywhere
                                color: Theme.pick("#ffffff", Theme.ink) }
                    }
                }
                Row {
                    anchors.right: parent.right
                    spacing: 10
                    Repeater {
                        model: [ { t: "Abrir", act: "open" }, { t: "Cerrar", act: "close" } ]
                        Rectangle {
                            id: btn
                            required property var modelData
                            width: 104; height: 42
                            radius: Theme.r(21)
                            color: modelData.act === "open" ? (btnTap.pressed ? Theme.qsWhitePress : Theme.qsWhite) : (btnTap.pressed ? Theme.qsRowPress : Theme.qsRow)
                            border.width: Theme.line(0); border.color: Theme.ink
                            Label { anchors.centerIn: parent; text: btn.modelData.t; font.pixelSize: 15
                                    color: btn.modelData.act === "open" ? Theme.qsWhiteInk : Theme.qsRowInk }
                            MouseArea {
                                id: btnTap
                                anchors.fill: parent
                                onClicked: {
                                    const e = root.info
                                    root.info = null
                                    if (btn.modelData.act === "open") { root.launch(e, null, true); if (root.opened >= 0) root.closeFolder() }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
