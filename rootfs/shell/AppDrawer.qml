// App drawer (a rofi of its own): pull down on the left part of the status
// bar (left of the island) and the screen blurs as it comes down with your
// finger, showing every installed app (desktop entries) in a grid with a
// search field on top. Tap an app to open it (a terminal tool opens in
// a kitty window); tap the search field to type
// (it shows the keyboard), the list filters as you type and Enter opens the
// first match. Long press an app and drag it to the dock to add it there
// (the drawer gives way as the icon moves; DockApps.qml). Push it back up from the search field, tap the empty
// space or swipe back to close.
//
// Same trick as the quick settings for the blur: a still capture of the
// screen taken when the pull starts, blurred by the progress.
//
// One full-screen transparent layer: closed, its input mask is only the
// pull zone on the bar.
import Quickshell
import Quickshell.Wayland
import QtQuick
import QtQuick.Effects
import QtQuick.Layouts

PanelWindow {
    id: drawer

    // 0 = closed, 1 = open; follows the finger while dragging
    property real progress: 0
    property bool dragging: false
    property real _dragFrom: 0
    readonly property bool expanded: progress > 0
    readonly property real travel: 260          // finger distance to open
    NumberAnimation { id: openAnim; target: drawer; property: "progress"; to: 1
                      duration: 380; easing.type: Easing.OutCubic }
    NumberAnimation { id: closeAnim; target: drawer; property: "progress"; to: 0
                      duration: Theme.animNormal; easing.type: Easing.OutCubic }

    function opening() {
        if (progress !== 0) return
        query.text = ""
        grid.positionViewAtBeginning()
        snapGaveUp = false
        snapWait.restart()
        snapLoader.active = false
        snapLoader.active = true
    }
    function open()  { opening(); closeAnim.stop(); openAnim.restart() }
    function close() {
        openAnim.stop(); closeAnim.restart()
        query.focus = false
        if (typedHere && Status.keyboardShown) Status.setKeyboard(false)
        typedHere = false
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
        awayAnim.stop(); openAnim.stop(); closeAnim.stop()
        progress = 0
        away = 0; carrying = false
    }
    function dragStart() { openAnim.stop(); closeAnim.stop(); opening(); _dragFrom = progress; dragging = true }
    function dragMove(dy) { progress = Math.max(0, Math.min(1, _dragFrom + dy / travel)) }
    function dragEnd() {
        if (!dragging) return       // once per drag (let go and cancel both end it)
        dragging = false
        if (_dragFrom < 0.5 ? progress > 0.33 : progress > 0.67) open(); else close()
    }
    // a pull that ended without its "let go" (the touch grab lost): never
    // stay half open, invisible, covering the screen and the gestures
    Timer {
        interval: 700; repeat: true
        running: !drawer.dragging && drawer.progress > 0 && drawer.progress < 0.98
                 && !openAnim.running && !closeAnim.running
        onTriggered: drawer.close()
    }

    function launch(entry) {
        if (!entry) return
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
    readonly property real cover: shown * (1 - away)
    onCoverChanged: Status.appDrawer = cover     // the bar and island fade out
    onProgressChanged: if (progress === 0 && !dragging) snapLoader.active = false
    property bool typedHere: false               // we showed the keyboard

    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "nx769j-app-drawer"
    TouchLog { name: "nx769j-app-drawer" }   // press log (TouchLog.qml)
    // the search field needs the keys (the on-screen keyboard types into
    // the focused surface): only while open
    WlrLayershell.keyboardFocus: drawer.progress === 1 ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
    mask: Region { item: drawer.expanded ? backdrop : pullZone }

    // Left part of the status bar (left of the island): pull down here.
    Item {
        id: pullZone
        anchors { top: parent.top; left: parent.left }
        width: Theme.islandLeft(parent.width)      // up to the island
        // bar hidden: only a thin strip at the top edge, not to cover the app
        // (also with an app fullscreen, bar shown or not: user request)
        height: Status.islandOpen ? 0 : Status.barHidden ? Theme.edgePull : Theme.barHeight + 6
        DragHandler {
            target: null
            xAxis.enabled: false
            dragThreshold: 4
            onActiveChanged: active ? drawer.dragStart() : drawer.dragEnd()
            onCanceled: if (drawer.dragging) drawer.dragEnd()
            onActiveTranslationChanged: if (active) drawer.dragMove(activeTranslation.y)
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
    MultiEffect {
        anchors.fill: parent
        source: snapLoader.item
        visible: drawer.snapReady && drawer.shown > 0
        autoPaddingEnabled: false
        blurEnabled: true
        blurMax: 64
        blur: drawer.shown
        opacity: 1 - drawer.away
    }
    Rectangle {
        id: backdrop
        anchors.fill: parent
        color: Theme.pick("#000000", Theme.drawerBack)
        opacity: Theme.pick(0.45, 1) * drawer.cover
        // a tap on the empty space closes (the grid's icons take their own)
        TapHandler {
            enabled: drawer.expanded
            onTapped: drawer.close()
        }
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
        anchors.topMargin: Theme.barHeight + 8
        // keep the grid above the keyboard while it is up
        anchors.bottomMargin: Status.keyboardShown ? drawer.keyboardHeight : Theme.navHeight
        visible: drawer.shown > 0
        opacity: Math.min(1, drawer.shown / 0.6) * (1 - drawer.away)
        // comes down a little and grows into place
        transform: Translate { y: -60 * (1 - drawer.shown) }
        scale: 0.94 + 0.06 * drawer.shown

        // Search field: also the handle to push the drawer back up.
        Rectangle {
            id: searchBox
            anchors { top: parent.top; horizontalCenter: parent.horizontalCenter }
            width: Math.min(parent.width - 32, 420)
            height: 46
            radius: Theme.r(23)
            color: Theme.pick("#33ffffff", "#ffffff")
            border.color: Theme.edge(query.activeFocus ? "#88ffffff" : "#22ffffff")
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
            TapHandler {
                // focus the field and bring up the keyboard
                onTapped: {
                    query.forceActiveFocus()
                    if (!Status.keyboardShown) { Status.setKeyboard(true); drawer.typedHere = true }
                }
            }
            DragHandler {
                target: null
                xAxis.enabled: false
                onActiveChanged: active ? drawer.dragStart() : drawer.dragEnd()
            onCanceled: if (drawer.dragging) drawer.dragEnd()
                onActiveTranslationChanged: if (active) drawer.dragMove(activeTranslation.y)
            }
        }

        GridView {
            id: grid
            anchors { top: searchBox.bottom; topMargin: 18; bottom: parent.bottom
                      horizontalCenter: parent.horizontalCenter }
            readonly property int columns: 4
            width: Math.min(parent.width - 16, 520)
            cellWidth: width / columns
            cellHeight: 96
            clip: true
            model: drawer.apps
            boundsBehavior: Flickable.DragOverBounds
            // the empty space under the last row closes, like the backdrop
            TapHandler { onTapped: drawer.close() }

            delegate: Item {
                id: cell
                required property var modelData
                required property int index
                width: grid.cellWidth
                height: grid.cellHeight
                // the icons come in one after another as it opens
                opacity: Math.max(0, Math.min(1, drawer.shown * 1.6 - Math.min(index, 12) * 0.04))

                Column {
                    anchors.centerIn: parent
                    spacing: 6
                    scale: touch.held ? 1.12 : touch.pressed ? 0.88 : 1
                    Behavior on scale { NumberAnimation { duration: Theme.animFast; easing.type: Easing.OutCubic } }
                    AppIcon {
                        anchors.horizontalCenter: parent.horizontalCenter
                        implicitWidth: Theme.appIcon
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
                    onClicked: drawer.launch(cell.modelData)
                    onPressAndHold: m => {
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
