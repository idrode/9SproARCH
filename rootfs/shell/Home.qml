// The home screen, like Android's: a grid of apps and folders over the
// wallpaper, only where no window is (WlrLayer.Bottom, and it takes a touch
// only on an empty workspace).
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
// Kept in ~/.local/state/nx769j-home.json: { items: [ {col, row, app} or
// {col, row, folder: {title, apps}} ] } (desktop entry ids). The first time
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

    property var items: []
    // the screen as the grid sees it (the home layer's size)
    property real sw: 558
    property real sh: 1240

    // ── The grid ────────────────────────────────────────────────────────
    readonly property int marginX: 12
    readonly property int cols: sw > sh ? 7 : 4
    readonly property real cellW: (sw - 2 * marginX) / cols
    readonly property int cellH: 118
    readonly property int top: Theme.barHeight + 50              // room for "Quitar" above
    readonly property int bottomRoom: Theme.navHeight + Theme.dockMargin + Theme.dockHeight + 8
    readonly property int rows: Math.max(1, Math.floor((sh - top - bottomRoom) / cellH))
    readonly property int iconSize: Theme.dockIcon               // 60
    readonly property int tileSize: 72                           // a folder
    readonly property int miniIcon: 38                           // 2 x 38 + 4 > 72: they stick out

    // the centre of an icon in a cell, screen coordinates
    function centreOf(col, row) {
        return Qt.point(marginX + (col + 0.5) * cellW, top + row * cellH + 10 + tileSize / 2)
    }
    function cellCentre(c) { return centreOf(c.col, c.row) }
    function itemCentre(i) {
        const it = items[i]
        return it ? centreOf(it.col, it.row) : Qt.point(sw / 2, sh / 2)
    }
    function cellAt(gx, gy) {
        const col = Math.floor((gx - marginX) / cellW)
        const row = Math.floor((gy - top) / cellH)
        if (col < 0 || col >= cols || row < 0 || row >= rows) return null
        return { col: col, row: row }
    }
    function indexIn(list, col, row) { return list.findIndex(it => it.col === col && it.row === row) }
    function indexAt(col, row) { return indexIn(items, col, row) }

    // ── For DockApps.qml ────────────────────────────────────────────────
    readonly property bool workspaceEmpty: {
        const ws = Hyprland.focusedWorkspace
        return !ws || !ws.toplevels || ws.toplevels.values.length === 0
    }
    function cellFor(gx, gy, source) {
        if (!workspaceEmpty || inRemoveZone(gx, gy)) return null
        return cellAt(gx, gy)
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
        return miniAt(it.col, it.row, Math.max(0, it.folder.apps.indexOf(appId)), it.folder.apps.length)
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
        const t = indexIn(list, cell.col, cell.row)
        if (source >= 0 && t === source) return
        if (t < 0) {
            if (source >= 0) list[source] = Object.assign({}, list[source], { col: cell.col, row: cell.row })
            else list.push({ uid: newUid(), col: cell.col, row: cell.row, app: appId })
        } else {
            const tgt = list[t]
            if (tgt.folder) {
                if (!tgt.folder.apps.includes(appId))
                    list[t] = Object.assign({}, tgt, { folder: { title: tgt.folder.title, apps: tgt.folder.apps.concat([appId]) } })
            } else if (tgt.app === appId) {
                if (source < 0 && fromFolder < 0) return     // the same app: nothing to do
            } else {
                list[t] = { uid: tgt.uid, col: tgt.col, row: tgt.row, folder: { title: "Carpeta", apps: [tgt.app, appId] } }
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
        else if (apps.length === 1) list[i] = { uid: it.uid, col: it.col, row: it.row, app: apps[0] }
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
    function launch(entry) {
        if (!entry) return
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
        if (n <= 1) return { x: 0, y: 0, s: 46 }
        if (n === 2) return { x: k === 0 ? -21 : 21, y: 0, s: 38 }
        if (n === 3) return k < 2 ? { x: k === 0 ? -21 : 21, y: -21, s: 38 } : { x: 0, y: 21, s: 38 }
        if (n === 4) return { x: k % 2 ? 21 : -21, y: k < 2 ? -21 : 21, s: 38 }
        if (k >= 9) return { x: 0, y: 0, s: 0 }
        return { x: (k % 3 - 1) * 25, y: (Math.floor(k / 3) - 1) * 25, s: 23 }
    }

    // ── Kept on disk ────────────────────────────────────────────────────
    function commit(list) {
        items = list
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
                items = o.items.filter(it => it && (typeof it.app === "string" || it.folder))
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
    readonly property int fcols: Math.min(3, Math.max(1, fnv))
    readonly property int fcell: 96
    readonly property int frowH: 112
    readonly property real cardW: fcols * fcell + 36
    readonly property real cardH: Math.max(1, Math.ceil(fnv / fcols)) * frowH + 32
    // the card with all its apps (where a carried one can go back in)
    readonly property int fcolsAll: Math.min(3, Math.max(1, fn))
    readonly property real cardWAll: fcolsAll * fcell + 36
    readonly property real cardHAll: Math.max(1, Math.ceil(fn / fcolsAll)) * frowH + 32
    // The open folder unfolds where its tile is: centred on it, kept on the
    // screen (room for the title above, the dock below)
    readonly property point folderFrom: folderItem ? centreOf(folderItem.col, folderItem.row) : Qt.point(sw / 2, sh / 2)
    function cardLeft(w) { return Math.max(12, Math.min(sw - w - 12, folderFrom.x - w / 2)) }
    function cardTop(h)  { return Math.max(Theme.barHeight + 56, Math.min(sh - Theme.navHeight - 16 - h, folderFrom.y - h / 2)) }
    readonly property real cardXAll: cardLeft(cardWAll)
    readonly property real cardYAll: cardTop(cardHAll)
    readonly property real cardX: cardLeft(cardW)
    readonly property real cardY: cardTop(cardH)
    function slotCentre(k) {
        return Qt.point(cardX + 18 + (k % fcols) * fcell + fcell / 2,
                        cardY + 16 + Math.floor(k / fcols) * frowH + 14 + Theme.dockIcon / 2)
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
    function dragDone() { release() }

    // ── The long press menu, and the app's info ─────────────────────────
    // menu: { index, app, x, y } (x, y: the top centre of the pressed icon;
    // index: the home item, or the folder the app is in when inFolder)
    property var menu: null
    property var info: null                      // a desktop entry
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
        mask: Region { item: root.workspaceEmpty ? whole : nothing }
        onWidthChanged: if (width > 0) root.sw = width
        onHeightChanged: if (height > 0) root.sh = height

        Item { id: whole; anchors.fill: parent }
        Item { id: nothing; width: 0; height: 0 }

        // "Quitar": shown while something of the home screen is carried
        Rectangle {
            id: removeZone
            x: root.marginX; y: Theme.barHeight + 4
            width: parent.width - 2 * root.marginX; height: root.top - Theme.barHeight - 12
            radius: Theme.r(height / 2)
            readonly property bool hot: (root.carrying && root.inRemoveZone(DockApps.x, DockApps.y))
                                      || (folderDrag.on && root.inRemoveZone(folderDrag.x, folderDrag.y))
            color: hot ? Theme.pick("#ff3b30", Theme.magenta) : Theme.pick("#000000", Theme.white)
            border.width: Theme.line(0); border.color: Theme.ink
            opacity: root.removing ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Theme.animFast } }
            Row {
                anchors.centerIn: parent
                spacing: 8
                Icon { text: "close"; font.pixelSize: 20; color: Theme.pick("#ffffff", Theme.ink) }
                Label { text: "Quitar"; font.pixelSize: 15; color: Theme.pick("#ffffff", Theme.ink) }
            }
        }

        // the cell an icon would land in
        Rectangle {
            readonly property var c: folderDrag.on ? folderDrag.cell : DockApps.homeCell
            readonly property bool free: c !== null && root.indexAt(c.col, c.row) < 0
            visible: c !== null && free
            width: root.tileSize + 12; height: width
            x: c ? root.centreOf(c.col, c.row).x - width / 2 : 0
            y: c ? root.centreOf(c.col, c.row).y - height / 2 : 0
            radius: Theme.r(22)
            color: Theme.pick("#33ffffff", "#5500ffff")
            border.width: Theme.line(0); border.color: Theme.ink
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
                    return it && it.uid === key ? it : (root.items.find(x => x.uid === key) || { col: 0, row: 0, app: "" })
                }
                readonly property bool isFolder: !!modelData.folder
                readonly property var entry: {
                    DesktopEntries.applications.values.length
                    return isFolder ? null : DesktopEntries.byId(modelData.app)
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
                readonly property point c: root.centreOf(modelData.col, modelData.row)
                // something carried is over this one: it grows to take it
                readonly property bool target: {
                    const h = folderDrag.on ? null : DockApps.homeCell
                    return h !== null && h.col === modelData.col && h.row === modelData.row
                           && DockApps.homeSource !== index
                }
                readonly property bool carried: (DockApps.active && DockApps.moved && DockApps.homeSource === index)
                                              || (folderDrag.on && folderDrag.index === index)
                // the open folder grows out of this tile: hidden meanwhile
                readonly property bool outOfTile: isFolder && root.shownFolder === index && root.progress > 0.01
                visible: isFolder || entry !== null
                width: root.cellW; height: root.cellH
                x: c.x - width / 2
                y: c.y - root.tileSize / 2 - 10
                opacity: carried ? 0.25 : 1

                // an app
                AppIcon {
                    visible: !cell.isFolder
                    x: (parent.width - width) / 2
                    y: 10 + (root.tileSize - width) / 2
                    implicitWidth: root.iconSize
                    icon: cell.entry ? cell.entry.icon : ""
                    scale: cell.target ? 1.15 : tap.pressed ? 0.9 : 1
                    Behavior on scale { NumberAnimation { duration: Theme.animFast; easing.type: Easing.OutCubic } }
                }
                // a folder: black like the dock and the island
                Rectangle {
                    id: tile
                    visible: cell.isFolder
                    x: (parent.width - width) / 2; y: 10
                    width: root.tileSize; height: width
                    radius: Theme.r(width * 0.2237)
                    color: cell.target ? Theme.pick("#26262a", Theme.mint) : Theme.pick("#000000", Theme.dockBack)
                    border.width: Theme.line(0); border.color: Theme.ink
                    opacity: cell.outOfTile ? 0 : 1
                    scale: cell.target ? 1.15 : tap.pressed ? 0.92 : 1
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
                    anchors { top: parent.top; topMargin: 10 + root.tileSize + 7; horizontalCenter: parent.horizontalCenter }
                    width: parent.width - 8
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideRight
                    text: cell.isFolder ? cell.modelData.folder.title : (cell.entry ? cell.entry.name : "")
                    font.pixelSize: 11
                    color: Theme.pick("#ffffff", Theme.ink)
                    style: Theme.neo ? Text.Normal : Text.Raised
                    styleColor: "#99000000"
                    opacity: cell.outOfTile ? 0 : 1
                }

                MouseArea {
                    id: tap
                    x: (parent.width - root.tileSize) / 2 - 10
                    width: root.tileSize + 20; height: parent.height
                    property bool held: false
                    pressAndHoldInterval: 380
                    preventStealing: held
                    onPressAndHold: m => {
                        const p = mapToItem(null, m.x, m.y)
                        held = true
                        if (cell.isFolder) {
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
                        if (!held) return
                        const p = mapToItem(null, m.x, m.y)
                        if (cell.isFolder) {
                            folderDrag.x = p.x; folderDrag.y = p.y
                            const c = root.cellFor(p.x, p.y, cell.index)
                            // a folder goes only to a free cell (or stays)
                            folderDrag.cell = c && root.indexAt(c.col, c.row) < 0 ? c : null
                        } else DockApps.move(p.x, p.y)
                    }
                    onReleased: {
                        if (!held) return
                        held = false
                        if (cell.isFolder) {
                            const i = folderDrag.index, c = folderDrag.cell
                            const out = root.inRemoveZone(folderDrag.x, folderDrag.y)
                            folderDrag.on = false; folderDrag.cell = null
                            if (out) root.removeAt(i)
                            else if (c) {
                                const list = root.items.slice()
                                list[i] = Object.assign({}, list[i], { col: c.col, row: c.row })
                                root.commit(list)
                            }
                        } else DockApps.end()
                    }
                    onCanceled: {
                        if (!held) return
                        held = false
                        if (cell.isFolder) { folderDrag.on = false; folderDrag.cell = null }
                        else DockApps.cancel()
                    }
                    onClicked: {
                        if (held) return
                        if (cell.isFolder) root.openFolder(cell.index)
                        else root.launch(cell.entry)
                    }
                }
            }
        }

        // the folder under the finger while it moves
        Rectangle {
            visible: folderDrag.on
            width: root.tileSize; height: width
            x: folderDrag.x - width / 2; y: folderDrag.y - height / 2
            scale: 1.12
            radius: Theme.r(width * 0.2237)
            color: Theme.pick("#000000", Theme.dockBack)
            border.width: Theme.line(0); border.color: Theme.ink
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
            color: Theme.pick("#ffffff", Theme.ink)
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
            color: Theme.pick("#000000", Theme.white)
            border.width: Theme.line(0); border.color: Theme.ink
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
                readonly property real s0: place.s / Theme.dockIcon
                // a little later each, so they pop one after another
                readonly property real q: Math.max(0, Math.min(1.15, (big.p - index * 0.04) / (1 - Math.min(index, 8) * 0.04)))
                x: sx + (ex - sx) * q - root.fcell / 2
                y: sy + (ey - sy) * q - 14 - Theme.dockIcon / 2
                width: root.fcell; height: root.frowH
                visible: entry !== null

                AppIcon {
                    x: (parent.width - width) / 2; y: 14
                    implicitWidth: Theme.dockIcon
                    icon: fi.entry ? fi.entry.icon : ""
                    scale: (fi.s0 + (1 - fi.s0) * fi.q) * (press.pressed && !press.held ? 0.88 : 1)
                    opacity: !big.folderSeen ? 0 : fi.carried ? 0 : 1
                }
                Label {
                    x: 3; y: 14 + Theme.dockIcon + 8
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
                                      x: fi.ex, y: fi.ey - Theme.dockIcon / 2 }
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
                        root.launch(fi.entry)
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
            y: m ? (above ? m.y - height - 12 : m.y + Theme.dockIcon + 30) : 0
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
                    model: [
                        { icon: "info", text: "Info de la app", act: "info" },
                        { icon: "close", text: menuBox.m && menuBox.m.inFolder ? "Quitar de la carpeta" : "Quitar", act: "remove" },
                    ]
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
                                if (row.modelData.act === "info") {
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
            width: parent.width - 48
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
                                    if (btn.modelData.act === "open") { root.launch(e); if (root.opened >= 0) root.closeFolder() }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
