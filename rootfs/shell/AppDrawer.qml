// App drawer (a rofi of its own): swipe up on an empty place of the home
// screen (Home.qml hands the swipe over) and it comes up from
// the bottom edge as a sheet of frosted glass, with your finger, as far as the
// top of the windows (the status bar and the island stay in sight), showing every installed app (desktop entries) in a grid with a
// search field on top. Tap an app to open it (a terminal tool opens in
// a kitty window); tap the search field to type
// (it shows the keyboard), the list filters as you type and Enter opens the
// first match. Long press an app and drag it to the dock to add it there
// (the drawer gives way as the icon moves; DockApps.qml). Swipe down (on the apps: with the list at its top) and the
// sheet goes back down with the finger; or tap the empty
// space or swipe back to close.
//
// Same trick as the quick settings for the blur: a still capture of the
// screen taken when the pull starts, blurred by the progress.
//
// One full-screen transparent layer: closed, its input mask is empty.
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import QtQuick
import QtQuick.Effects
import QtQuick.Layouts

PanelWindow {
    id: drawer

    // 0 = closed, 1 = open; follows the finger while dragging
    property real progress: 0
    property bool dragging: false
    // the "tarjeta" theme: the panels.s black, and it bounces on arriving
    // (past 1 the sheet goes a little higher than its place and springs back)
    readonly property bool card: Theme.name === "tarjeta"
    SequentialAnimation {
        id: arrive
        NumberAnimation { target: drawer; property: "progress"; to: 1.045; duration: 260; easing.type: Easing.OutCubic }
        NumberAnimation { target: drawer; property: "progress"; to: 1; duration: 520
                          easing.type: Easing.OutElastic; easing.amplitude: 1; easing.period: 0.5 }
    }
    NumberAnimation { id: settle; target: drawer; property: "progress"; to: 1; duration: 520
                      easing.type: Easing.OutElastic; easing.amplitude: 1; easing.period: 0.5 }
    property real _dragFrom: 0
    readonly property bool expanded: progress > 0
    // where the sheet stops: the top edge of the windows (nx769j.lua: their
    // gaps_out below the bar's reserved room; none with the bar hidden)
    readonly property real sheetTop: Theme.side ? 0 : Math.round(Theme.barHeight * Status.barZoneP) + Theme.pick(6, 10)
    readonly property real span: Math.max(1, (height > 100 ? height : screen.height) - sheetTop)   // what it travels
    property real gain: 1                       // sheet px per finger px
    NumberAnimation { id: openAnim; target: drawer; property: "progress"; to: 1
                      duration: 380; easing.type: Easing.OutCubic }
    NumberAnimation { id: closeAnim; target: drawer; property: "progress"; to: 0
                      duration: Theme.animNormal; easing.type: Easing.OutCubic }

    function opening() {
        if (progress !== 0) return
        if (Theme.side && Status.keyboardShown) Status.setKeyboard(false)      // it would be over the drawer there
        query.text = ""
        grid.positionViewAtBeginning()
        snapGaveUp = false
        snapWait.restart()
        snapLoader.active = false
        snapLoader.active = true
    }
    function open() {
        opening(); closeAnim.stop(); openAnim.stop(); arrive.stop(); settle.stop()
        if (!card) openAnim.restart()
        else if (progress < 0.999) arrive.restart()
        else settle.restart()      // let go after pulling past the top
    }
    function close() {
        openAnim.stop(); arrive.stop(); settle.stop(); closeAnim.restart()
        query.focus = false
        if (typedHere && Status.keyboardShown) Status.setKeyboard(false)
        typedHere = false
    }
    // focus the search field and bring up the keyboard
    function search() {
        query.forceActiveFocus()
        if (!Status.keyboardShown) { Status.setKeyboard(true); typedHere = true }
    }
    function toggle() { expanded ? close() : open() }

    // An app on its way to the dock: the drawer fades out but stays mapped
    // and "open", it holds the touch until the finger lifts.
    property bool carrying: false
    property real away: 0
    NumberAnimation { id: awayAnim; target: drawer; property: "away"; to: 1
                      duration: 200; easing.type: Easing.OutCubic }
    function carry() {
        if (carrying) return
        carrying = true
        query.focus = false
        if (Status.keyboardShown) Status.setKeyboard(false)
        typedHere = false
        awayAnim.restart()
    }
    function carried() {
        if (!carrying) return
        awayAnim.stop(); openAnim.stop(); closeAnim.stop(); arrive.stop(); settle.stop()
        progress = 0
        away = 0; carrying = false
    }
    // The finger moves the sheet. Opening, `gain` makes it full when the
    // finger gets to the top; closing, it goes 1:1.
    function dragStart(g) {
        openAnim.stop(); closeAnim.stop(); arrive.stop(); settle.stop(); opening()
        _dragFrom = progress; gain = g || 1
        _track = []; dragging = true
    }
    function dragMove(up) {       // px up since dragStart
        const p = _dragFrom + up * gain / span, over = p - 1
        // past the top it gives, like a rubber band
        progress = card && over > 0 ? 1 + 0.06 * (1 - 1 / (1 + 6 * over)) : Math.max(0, Math.min(1, p))
        const now = Date.now()
        _track = _track.filter(s => now - s.t < 100).concat([{ t: now, up: up }])
    }
    property var _track: []       // the last 100 ms of the finger, for its speed
    function dragEnd() {
        if (!dragging) return       // once per drag (let go and cancel both end it)
        dragging = false
        const now = Date.now(), t = _track.filter(s => now - s.t < 100)
        const v = t.length > 1 ? (t[t.length - 1].up - t[0].up) / Math.max(16, now - t[0].t) : 0   // px/ms, + up
        // a flick goes where it points; let go slowly, a quarter of the way is enough
        if (Math.abs(v) > 0.4 ? v > 0 : progress > (_dragFrom < 0.5 ? 0.25 : 0.75)) open(); else close()
    }
    // a pull that ended without its "let go" (the touch grab lost): never
    // stay half open, invisible, covering the screen and the gestures
    Timer {
        interval: 700; repeat: true
        running: !drawer.dragging && drawer.progress > 0 && drawer.progress < 0.98
                 && !openAnim.running && !closeAnim.running && !arrive.running
        onTriggered: drawer.close()
    }

    function launch(entry, spot) {
        if (!entry) return
        if (DockApps.raise(entry, spot)) { close(); return }
        Status.joinWindows()
        // terminal tools (Terminal=true: nvim, yazi, htop...) in a kitty
        // window; the rest as their desktop entry says
        if (entry.runInTerminal)
            Quickshell.execDetached({
                command: ["kitty", "--directory", entry.workingDirectory || Quickshell.env("HOME")].concat(entry.command),
                workingDirectory: entry.workingDirectory || Quickshell.env("HOME"),
            })
        else
            entry.execute()
        close()
    }

    // capture first (a frame or two), so it never contains the drawer itself
    property bool snapGaveUp: false
    Timer { id: snapWait; interval: 200; onTriggered: drawer.snapGaveUp = true }
    readonly property bool snapReady: snapLoader.item ? snapLoader.item.hasContent : false
    readonly property real shown: snapReady || snapGaveUp ? progress : 0
    onProgressChanged: if (progress === 0 && !dragging) snapLoader.active = false
    property bool typedHere: false               // we showed the keyboard

    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: Theme.side ? WlrLayer.Top : WlrLayer.Overlay      // noctara: under the strip's icons and line
    WlrLayershell.namespace: "nx769j-app-drawer"
    TouchLog { name: "nx769j-app-drawer" }   // press log (TouchLog.qml)
    // the search field needs the keys (the on-screen keyboard types into
    // the focused surface): only while open
    WlrLayershell.keyboardFocus: drawer.progress === 1 ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
    mask: Region { item: drawer.expanded ? whole : nothing }
    // no window while closed (its buffers are some 60 MB), but for a little after
    visible: expanded || dragging || snapLoader.active || linger.running
    onExpandedChanged: if (expanded) linger.stop(); else linger.restart()
    onDraggingChanged: if (!dragging && progress === 0) snapLoader.active = false
    Timer { id: linger; interval: 10000 }

    Item { id: nothing; width: 0; height: 0 }
    Item { id: whole; anchors.fill: parent }
    // Swipe down: the sheet goes with the finger. It only watches (no
    // grab), so the list scrolls and the icons are pressed as always;
    // once it is a pull, the list stands still and no icon opens. In an
    // item over them all: under the icons it would not get their touches.
    Item {
        anchors.fill: parent
        z: 1
        // All the taps but those on the icons (they take their own): the
        // search field, and any empty space, which closes.
        TapHandler {
            enabled: drawer.expanded
            onTapped: ev => {
                if (pull.pulled) return
                const x = ev.position.x, y = ev.position.y
                const p = grid.mapFromItem(null, x, y)
                if (searchBox.contains(searchBox.mapFromItem(null, x, y))) drawer.search()
                else if (p.y < 0 || !grid.itemAt(p.x, p.y + grid.contentY)) drawer.close()
            }
        }
        PointHandler {
            id: pull
            property bool pulling: false
            property bool pulled: false       // this touch was a pull: not a tap
            property bool may: false
            property point from
            readonly property int start: 8    // px down before it is a pull
            onActiveChanged: {
                if (active) {
                    from = point.scenePressPosition
                    pulled = false
                    const p = grid.mapFromItem(null, from.x, from.y)
                    may = drawer.progress > 0 && !drawer.dragging && !drawer.carrying
                          && (p.y < 0 || grid.contentY <= grid.originY + 1)
                } else if (pulling) { pulling = false; drawer.dragEnd() }
            }
            onPointChanged: {
                if (!active || (!may && !pulling)) return
                const dx = Math.abs(point.scenePosition.x - from.x), down = point.scenePosition.y - from.y
                if (!pulling) {
                    if (DockApps.active || dx > 16 || down < -start) { may = false; return }
                    if (down < start || down < dx) return
                    pulling = pulled = true
                    query.focus = false
                    drawer.dragStart(1)
                }
                drawer.dragMove(start - down)
            }
        }
    }

    // ── The blurred screen behind ───────────────────────────────────────
    Loader {
        id: snapLoader
        anchors.fill: parent
        active: false
        sourceComponent: ScreencopyView {
            captureSource: drawer.screen
            live: false
            visible: false
        }
    }
    // The sheet: slides up from the bottom edge. What it covers shows blurred
    // in it: the capture stands still behind it, only the sheet moves.
    ClippingRectangle {
        id: sheet
        width: parent.width
        height: drawer.span + Math.max(0, drawer.shown - 1) * drawer.span     // no gap below on the bounce
        y: drawer.height - drawer.span * drawer.shown
        visible: drawer.shown > 0
        opacity: 1 - drawer.away
        color: drawer.card ? "#000000" : Theme.pick("#1c1c1e", Theme.drawerBack)      // no capture: plain
        topLeftRadius: Theme.r(30)                          // as the windows
        topRightRadius: Theme.r(30)
        MultiEffect {
            y: -sheet.y
            width: drawer.width; height: drawer.height
            source: snapLoader.item
            visible: drawer.snapReady
            autoPaddingEnabled: false
            blurEnabled: true
            blurMax: 64
            blur: 1
            saturation: Theme.veilFade
        }
        Rectangle { anchors.fill: parent; color: Theme.sd(Theme.sSurface, Theme.pick("#000000", Theme.white)); opacity: drawer.card ? 0.9 : Theme.sd(0.78, Theme.pick(0.45, Theme.veil)) }
    }

    // ── The apps ────────────────────────────────────────────────────────
    // Visible desktop entries, by name; filtered by the search text over
    // the name, generic name, keywords and command.
    readonly property var apps: {
        const q = query.text.trim().toLowerCase()
        const list = DesktopEntries.applications.values.filter(e => !e.noDisplay)
        const hit = e => !q || [e.name, e.genericName, e.comment, (e.keywords || []).join(" "), e.id]
                              .some(s => s && s.toLowerCase().includes(q))
        return list.filter(hit).sort((a, b) => {
            // a name that starts with the text comes first
            if (q) {
                const sa = a.name.toLowerCase().startsWith(q), sb = b.name.toLowerCase().startsWith(q)
                if (sa !== sb) return sa ? -1 : 1
            }
            return a.name.toLowerCase().localeCompare(b.name.toLowerCase())
        })
    }

    Item {
        id: content
        anchors.fill: parent
        anchors.topMargin: drawer.sheetTop + (Theme.side ? Theme.barHeight + 14 : 32)
        // keep the grid above the keyboard while it is up
        anchors.bottomMargin: Status.keyboardShown ? drawer.keyboardHeight : Theme.navHeight
        visible: drawer.shown > 0
        opacity: 1 - drawer.away
        transform: Translate { y: sheet.y - drawer.sheetTop }      // on the sheet

        // Search field
        Rectangle {
            id: searchBox
            anchors { top: parent.top; horizontalCenter: parent.horizontalCenter }
            width: Math.min(parent.width - 76, 720)       // in line with the icons' sides
            height: 46
            radius: Theme.r(23)
            color: Theme.sd(Theme.sFill, Theme.pick("#33ffffff", "#ffffff"))
            border.color: Theme.edge(Theme.tone(query.activeFocus ? "#88ffffff" : "#22ffffff"))
            border.width: Theme.line(1)
            HardShadow { off: 5 }
            Behavior on border.color { ColorAnimation { duration: Theme.animFast } }

            RowLayout {
                anchors { fill: parent; leftMargin: 16; rightMargin: 16 }
                spacing: 10
                Icon { text: "search"; font.pixelSize: 20; color: Theme.fgDim }
                TextInput {
                    id: query
                    Layout.fillWidth: true
                    color: Theme.fg
                    font.family: Theme.font
                    font.pixelSize: 15
                    clip: true
                    selectByMouse: false
                    onAccepted: if (drawer.apps.length > 0) drawer.launch(drawer.apps[0])
                    Keys.onEscapePressed: drawer.close()
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: query.text === ""
                        text: "Buscar aplicaciones"
                        color: Theme.fgDim
                        font: query.font
                    }
                }
                Icon {
                    visible: query.text !== ""
                    text: "close"
                    font.pixelSize: 18
                    color: Theme.fgDim
                    TapHandler { onTapped: query.text = "" }
                }
            }
        }

        GridView {
            id: grid
            anchors { top: searchBox.bottom; topMargin: 18; bottom: parent.bottom
                      horizontalCenter: parent.horizontalCenter }
            // as the home screen: four across, more with the phone on its side
            width: parent.width - 16
            readonly property int columns: Math.max(4, Math.floor(width / 133))
            cellWidth: width / columns
            cellHeight: 118
            clip: true
            model: drawer.apps
            boundsBehavior: Flickable.StopAtBounds
            interactive: !pull.pulling

            delegate: Item {
                id: cell
                required property var modelData
                required property int index
                width: grid.cellWidth
                height: grid.cellHeight

                Column {
                    anchors.centerIn: parent
                    spacing: 6
                    scale: touch.held ? 1.12 : touch.pressed ? 0.88 : 1
                    Behavior on scale { NumberAnimation { duration: Theme.animFast; easing.type: Easing.OutCubic } }
                    AppIcon {
                        id: cellIcon
                        anchors.horizontalCenter: parent.horizontalCenter
                        implicitWidth: Theme.homeIcon
                        icon: cell.modelData.icon
                    }
                    Label {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: grid.cellWidth - 8
                        horizontalAlignment: Text.AlignHCenter
                        text: cell.modelData.name
                        font.pixelSize: 11
                        elide: Text.ElideRight
                    }
                }
                // highlight the one Enter would open
                Rectangle {
                    anchors.fill: parent
                    anchors.margins: 4
                    radius: Theme.r(18)
                    color: Theme.pick("#22ffffff", Theme.mint)
                    border { width: Theme.line(0); color: Theme.ink }
                    visible: cell.index === 0 && query.text !== ""
                    z: -1
                }
                MouseArea {
                    id: touch
                    anchors.fill: parent
                    property bool held: false
                    pressAndHoldInterval: 380
                    preventStealing: held       // held: the grid does not scroll
                    onClicked: if (!pull.pulled) {
                        const p = cellIcon.mapToItem(null, cellIcon.width / 2, cellIcon.height / 2)
                        drawer.launch(cell.modelData, { x: p.x, y: p.y, s: cellIcon.width })
                    }
                    onPressAndHold: m => {
                        if (pull.pulled) return
                        const p = mapToItem(null, m.x, m.y)
                        held = true
                        DockApps.begin(cell.modelData.id, null, p.x, p.y)
                    }
                    onPositionChanged: m => {
                        if (!held) return
                        const p = mapToItem(null, m.x, m.y)
                        DockApps.move(p.x, p.y)
                        if (DockApps.moved) drawer.carry()
                    }
                    onReleased: { if (held) { DockApps.end(); held = false; drawer.carried() } }
                    onCanceled: { if (held) { DockApps.cancel(); held = false; drawer.carried() } }
                }
            }
        }

        Label {
            anchors.centerIn: grid
            visible: drawer.apps.length === 0
            text: "Nada para «" + query.text + "»"
            color: Theme.fgDim
        }
    }

    // the on-screen keyboard (wvkbd -H 370, logical px) over the bottom bar
    readonly property int keyboardHeight: 370 + Theme.navHeight
}
