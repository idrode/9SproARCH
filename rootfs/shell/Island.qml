// The island: a black capsule over the centre of the status bar, wide like
// the iPhone's Dynamic Island. It is meant to become a control centre for
// the open apps; for now it opens into a black card with the system view of
// the laptop's island (SysHtopView: an htop-like header, text only) and the
// calendar (DatePage). More panels go into the card's column; `mode` picks the one
// shown: "sys" (the default) or "wallpaper" (WallpaperPage.qml, opened
// from the quick settings or `qs ipc call island wallpapers`). Back to
// "sys" once closed.
//
// It follows the finger, like the quick settings: `progress` goes 0
// (closed) .. 1 (open) and drives its size, place, corners and fades.
// Pulled past open it stretches downwards like a rubber band; let go, it
// springs to open (with a little bounce) or eases closed, depending on the
// direction you were pulling. Open, a drag up anywhere (card or screen)
// closes it the same way. A tap opens it, a tap outside closes it.
// With a song playing in Lemon (Media.qml) the closed capsule shows its
// cover and title, and a tap grows it only a little, into a small player
// (`mini`, MiniPlayer.qml); a pull down still opens the whole card.
// (Quick settings live in QuickPanel.qml, pulled from the bar's right part.)
//
// One full-screen transparent layer holds both states, so the morph is just
// a Rectangle changing size (each frame on the GPU), not a Wayland surface
// being resized. The input mask (Region) is the capsule while closed, so
// touches anywhere else go to the windows below; open, it is the whole
// screen, so a tap or a drag outside the card reaches it too.
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQuick
import QtQuick.Layouts
import Qt.labs.folderlistmodel

PanelWindow {
    id: root

    // ── State: 0 closed .. 1 open, past 1 stretched ─────────────────────
    property real progress: 0
    property bool dragging: false

    // Over the lock screen (hypr layer rule above_lock): the notices and the
    // song only, nothing that changes the phone or opens an app. Set by
    // nx769j-lock (IPC "island lock"); only the compositor can unset it.
    property bool locked: false
    property int unlockedPage: 0
    onLockedChanged: {
        close()
        if (locked) { unlockedPage = page; page = 0 } else page = unlockedPage
    }
    Process {
        id: lockCheck
        command: ["hyprctl", "locked"]
        running: true       // also a shell (re)started while locked
        stdout: StdioCollector { onStreamFinished: root.locked = text.trim() === "true" }
    }
    Timer { interval: 1000; repeat: true; running: root.locked; onTriggered: lockCheck.running = true }
    readonly property bool cardOpen: progress > 0.001 || dragging
    readonly property bool expanded: cardOpen || miniOpen      // the card or the small player
    // the small player: 0 closed .. 1 open (past 1 while it bounces)
    property bool miniOpen: false
    property real mini: 0
    readonly property real m: Math.max(0, Math.min(1, mini))
    SpringAnimation { id: miniSpring; target: root; property: "mini"; to: 1
                      spring: 3.2; damping: 0.32; mass: 1; epsilon: 0.002 }
    NumberAnimation { id: miniEase; target: root; property: "mini"; to: 0
                      duration: Theme.animShrink; easing.type: Easing.OutCubic }
    function openMini() {
        if (!Media.shown) return
        miniOpen = true
        miniEase.stop(); miniSpring.restart()
    }
    function closeMini() {
        if (!miniOpen) return
        miniOpen = false
        miniSpring.stop(); miniEase.restart()
    }
    Binding { target: Media; property: "held"; value: root.miniOpen }
    Binding { target: Theme; property: "islandCard"; value: root.cardOpen }
    Connections {
        target: Media
        function onShownChanged() { if (!Media.shown) root.closeMini() }    // Lemon closed
    }
    readonly property real p: Math.max(0, Math.min(1, progress))   // the morph, 0..1
    readonly property real stretchPx: Math.max(0, progress - 1) * 220

    // open: a spring (overshoots into the stretch: the bounce);
    // closed: eased, so the capsule never goes below its size
    SpringAnimation { id: springOpen; target: root; property: "progress"; to: 1
                      spring: 3.2; damping: 0.3; mass: 1; epsilon: 0.002 }
    NumberAnimation { id: easeClose; target: root; property: "progress"; to: 0
                      duration: Theme.animShrink; easing.type: Easing.OutCubic }
    // pages, swiped sideways: date, system, notices, GitHub, then the wallpapers 8 by 8
    property int page: 0                       // the last one seen: reopens there
    readonly property var pages: {
        if (locked) return [{ k: "notif" }]
        const p = [{ k: "date" }, { k: "sys" }, { k: "notif" }, { k: "github" }]
        const n = Math.max(1, Math.ceil(wallFiles.count / 8))
        for (let i = 0; i < n; i++) p.push({ k: "wall", start: i * 8 })
        return p
    }
    FolderListModel {
        id: wallFiles
        folder: "file://" + Status.wallDir
        nameFilters: ["*.png", "*.jpg", "*.jpeg", "*.webp"]
        showDirs: false
        sortField: FolderListModel.Name
        caseSensitive: false
    }
    // Shown / hidden with the status bar (Status.barHidden): like the dock,
    // a spring from a small pill (bounces a little past full size) and
    // eased away, scaled from the top centre (Dock.qml's openAnim).
    // The animated value lives in Status (barShow), shared with the bar.
    readonly property real showP: Status.barShow
    // the open card is never scaled
    readonly property real showK: expanded || locked ? 1 : Math.max(showP, bell)

    // the side switch was moved (Silence.qml): the closed capsule shows the
    // bell for a moment, also with the bar hidden
    property bool bellOn: false
    property real bell: bellOn ? 1 : 0
    Behavior on bell { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
    Connections {
        target: Silence
        function onMovedChanged() { root.bellOn = true; bellTimer.restart() }
    }
    Timer { id: bellTimer; interval: 2000; onTriggered: root.bellOn = false }

    function open()   { closeMini(); easeClose.stop(); springOpen.restart() }
    function pageOf(k) { return pages.findIndex(x => x.k === k) }
    function openWallpapers() { openPage(pageOf("wall")) }
    function openNotices() { openPage(pageOf("notif")) }
    function openGitHub() { openPage(pageOf("github")) }
    // a page with a list that scrolls: the card's drag must not take the
    // finger away from it (the dots and the dimmed screen still close)
    readonly property bool scrolls: !!(pager.currentItem && pager.currentItem.item && pager.currentItem.item.scrolls)
    readonly property int dragGrab: scrolls
        ? PointerHandler.CanTakeOverFromHandlersOfDifferentType | PointerHandler.ApprovesTakeOverByAnything
        : PointerHandler.CanTakeOverFromItems | PointerHandler.CanTakeOverFromHandlersOfDifferentType
          | PointerHandler.ApprovesTakeOverByAnything
    Connections { target: Status; function onWallpapersAsked() { root.openWallpapers() } }
    Connections {       // the updates' banner was tapped
        target: Updates
        function onAsked() {
            root.openNotices()
            Qt.callLater(() => { const i = pager.currentItem; if (i && i.item && i.item.showUpdates) i.item.showUpdates() })
        }
    }
    function openPage(i) { if (locked) i = 0; page = i; pager.positionViewAtIndex(i, ListView.Beginning); pager.currentIndex = i; open() }
    function close()  { closeMini(); springOpen.stop(); easeClose.restart() }
    function toggle() { progress > 0.5 ? close() : open() }

    // ── Dragging: finger px <-> progress ────────────────────────────────
    readonly property real openDistance: Math.max(120, openHeight - compactHeight)
    property real _from: 0
    property real _lastDy: 0
    function dragStart() {
        springOpen.stop(); easeClose.stop()
        _from = progress; _lastDy = 0
        dragging = true
    }
    function dragMove(dy) {
        _lastDy = dy
        const raw = Math.min(_from, 1) + dy / openDistance
        if (raw <= 1) { progress = Math.max(0, raw); return }
        const over = raw - 1            // rubber band past open
        progress = 1 + 0.25 * (1 - 1 / (1 + 2.5 * over))
    }
    function dragEnd() {
        if (!dragging) return
        dragging = false
        // past a quarter in the direction pulled: go on; less: back
        if (progress >= 1) open()
        else if (_lastDy > 0) progress > 0.25 ? open() : close()
        else progress < 0.75 ? close() : open()
    }

    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay       // over the on-screen keyboard
    WlrLayershell.namespace: "nx769j-island"
    TouchLog { name: "nx769j-island" }   // press log (TouchLog.qml)
    // the date page's form types a title: keys only while it is open
    WlrLayershell.keyboardFocus: Events.editing ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
    // bar hidden (Status.barHidden): no capsule and no input while closed
    // capsuleHit, not capsule: Region maps the item to the scene with its
    // transforms, and the capsule's show / hide Scale is not a geometry
    // change, so the region taken while it was small stayed small.
    mask: Region { item: root.expanded ? scrim : (Status.barHidden && !root.locked ? noInput : capsuleHit) }
    Item { id: noInput; width: 0; height: 0 }
    Item { id: capsuleHit; x: capsule.x; y: capsule.y; width: capsule.width; height: capsule.height }
    onExpandedChanged: {
        if (expanded) lockCheck.running = true
        Status.islandOpen = expanded
        if (!expanded) Events.editing = false
    }

    // Price alerts of hyperV are read once: those the notices page showed
    // go away when the card closes (they are not kept in the list forever)
    property var seenAlerts: []
    readonly property bool seeing: progress > 0.6        // open enough to read
    onSeeingChanged: noteAlerts()
    function noteAlerts() {
        if (!seeing || !pages[page] || pages[page].k !== "notif") return
        const seen = seenAlerts.slice()
        Notifs.list.values.forEach(n => { if (n.hints && n.hints["x-nx769j-hyperv"] && seen.indexOf(n) < 0) seen.push(n) })
        seenAlerts = seen
    }
    onPageChanged: noteAlerts()
    onCardOpenChanged: {
        if (cardOpen) { seenAlerts = []; return }
        const live = Notifs.list.values
        seenAlerts.filter(n => live.indexOf(n) >= 0).forEach(n => n.dismiss())
        seenAlerts = []
    }
    Connections {       // one arrives while the page is open
        target: Notifs
        function onBannerSerialChanged() { Qt.callLater(root.noteAlerts) }
    }

    // Dims the screen behind the open card; a tap here closes it, a drag
    // up here closes it too.
    Rectangle {
        id: scrim
        anchors.fill: parent
        color: "#000000"
        opacity: 0.45 * root.p
        // Pointer handlers under the card get its taps too: close only
        // when the tap is outside the card.
        TapHandler {
            enabled: root.expanded && !root.dragging
            onTapped: eventPoint => {
                const p = scrim.mapToItem(capsule, eventPoint.position)
                if (!capsule.contains(p)) root.close()
            }
        }
        DragHandler {
            enabled: root.cardOpen
            grabPermissions: root.dragGrab
            target: null
            xAxis.enabled: false
            dragThreshold: 8
            onActiveChanged: active ? root.dragStart() : root.dragEnd()
            onActiveTranslationChanged: if (active) root.dragMove(activeTranslation.y)
        }
    }

    // ── The capsule ─────────────────────────────────────────────────────

    readonly property int cardWidth: width - 16
    // closed: size and place in Theme (islandWidth / Height / Shift)
    readonly property int compactHeight: Theme.islandHeight
    readonly property int compactShift: Theme.islandShift
    // "negro": short, but for a song or a price
    readonly property bool bare: Theme.name === "negro" && !Media.shown && !Crypto.inIsland
    readonly property int restWidth: bare ? Theme.islandShort : Theme.islandWidth
    Binding { target: Theme; property: "islandNow"; value: root.restWidth }
    property real compactWidth: restWidth
    Behavior on compactWidth { NumberAnimation { duration: Theme.animNormal; easing.type: Easing.OutCubic } }
    readonly property real compactY: Theme.barTop + (Theme.barHeight - Theme.barTop - compactHeight) / 2
    readonly property real openHeight: card.implicitHeight + 36
    function mix(a, b) { return a + (b - a) * root.p }
    // what the card grows from: the capsule or the small player
    function base(a, b) { return a + (b - a) * root.mini }
    readonly property real miniHeight: player.implicitHeight + 32

    Rectangle {     // neo: its hard shadow (a child would be clipped)
        visible: Theme.neo && capsule.visible
        opacity: capsule.opacity
        x: capsule.x + off; y: capsule.y + off
        readonly property real off: root.mix(4, 6)
        width: capsule.width; height: capsule.height
        color: Theme.ink
        transform: Scale {
            origin.x: capsule.width / 2
            xScale: 0.35 + 0.65 * root.showK
            yScale: 0.55 + 0.45 * root.showK
        }
    }
    Rectangle {
        id: capsule
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.horizontalCenterOffset: root.mix(root.base(root.compactShift, 0), 0)
        y: root.mix(root.base(root.compactY, 8), 8)
        // stretched: longer, and a touch wider, like a membrane pulled down
        width:  root.mix(root.base(root.compactWidth, root.cardWidth), root.cardWidth) + root.stretchPx * 0.06
        height: root.mix(root.base(root.compactHeight, root.miniHeight), root.openHeight) + root.stretchPx
        radius: Theme.r(root.mix(root.base(root.compactHeight / 2, 34), 40))
        // black, no border (iPhone); neo: white
        color: !Theme.neo ? "#000000" : root.expanded ? Theme.qsPanel : Theme.islandBack
        Behavior on color { enabled: Theme.neo; ColorAnimation { duration: 180 } }
        border { width: Theme.hue(1, Theme.line(0)); color: Theme.hue(Qt.rgba(1, 1, 1, 0.3 * root.p), Theme.ink) }
        visible: opacity > 0        // also with an app fullscreen (user request)
        opacity: root.expanded || root.locked ? 1 : Math.min(1, root.showK * 2.5) * Status.barOpacity   // quick settings coming down
        transform: Scale {
            origin.x: capsule.width / 2
            origin.y: 0               // grows down from the top edge
            xScale: 0.35 + 0.65 * root.showK
            yScale: 0.55 + 0.45 * root.showK
        }
        clip: true

        TapHandler { enabled: !root.expanded; onTapped: Media.shown ? root.openMini() : root.open()
                     onLongPressed: if (!root.locked && !Media.shown && Crypto.inIsland) Crypto.open(Crypto.inIsland) }
        DragHandler {
            grabPermissions: root.dragGrab
            target: null
            xAxis.enabled: false
            dragThreshold: 6
            onActiveChanged: active ? root.dragStart() : root.dragEnd()
            onActiveTranslationChanged: if (active) root.dragMove(activeTranslation.y)
        }

        // Closed: empty, just the black capsule (user request), but for the
        // song playing: cover and title.
        Row {
            x: 9
            anchors.verticalCenter: parent.verticalCenter
            spacing: 9
            opacity: Media.shown ? Math.max(0, 1 - Math.max(root.m, root.p, root.bell) * 3) : 0
            visible: opacity > 0
            Behavior on opacity { enabled: !root.expanded; NumberAnimation { duration: Theme.animNormal } }
            CoverArt { size: 30; radius: Theme.r(15) }
            Label {
                width: Theme.islandWidth - 30 - 9 - 9 - 16
                anchors.verticalCenter: parent.verticalCenter
                text: Media.title
                textFormat: Text.PlainText
                elide: Text.ElideRight
            }
        }

        // Closed, without a song: the price of the pair pinned in hyperV
        // (Crypto.qml). A long press opens the app on it.
        Row {
            id: coin
            readonly property var d: Crypto.about(Crypto.inIsland)
            anchors.centerIn: parent
            spacing: 9
            opacity: Crypto.inIsland && !Media.shown ? Math.max(0, 1 - Math.max(root.m, root.p, root.bell) * 3) * (Crypto.stale ? 0.45 : 1) : 0
            visible: opacity > 0
            CoinBadge { anchors.verticalCenter: parent.verticalCenter; size: 28; base: coin.d.base }
            Column {
                anchors.verticalCenter: parent.verticalCenter
                Label { text: coin.d.last; font.family: Theme.barFont; font.pixelSize: 16; font.weight: Font.Bold }
                Label { text: coin.d.base + "  " + coin.d.pct; font.pixelSize: 11; color: Crypto.upColor(coin.d.up) }
            }
        }

        // Closed, "negro", nothing to say: an orange line
        Rectangle {
            anchors.centerIn: parent
            width: 28; height: 2.5; radius: height / 2
            color: Theme.orange
            opacity: root.bare ? Math.max(0, 1 - Math.max(root.m, root.p, root.bell) * 3) : 0
            visible: opacity > 0
            Behavior on opacity { enabled: !root.expanded; NumberAnimation { duration: Theme.animNormal } }
        }

        // Closed, the side switch just moved: silenced or not.
        Row {
            anchors.centerIn: parent
            spacing: 8
            opacity: root.bell * Math.max(0, 1 - Math.max(root.m, root.p) * 3)
            visible: opacity > 0
            BarGlyph {
                text: Silence.on ? "\u{F009B}" : "\u{F009A}"     // bell_off / bell
                color: Silence.on ? Theme.fg : Theme.qsMintText
                anchors.verticalCenter: parent.verticalCenter
            }
            Label {
                text: Silence.on ? "Silencio" : "Sonido"
                anchors.verticalCenter: parent.verticalCenter
            }
        }

        // ── A little open: the player ───────────────────────────────────
        MiniPlayer {
            id: player
            x: 16; y: 16
            width: root.cardWidth - 32      // fixed: no reflow while it grows
            active: root.miniOpen
            canOpen: !root.locked
            onOpened: root.closeMini()
            enabled: root.miniOpen && !root.cardOpen
            opacity: Math.max(0, (root.m - 0.35) / 0.65) * Math.max(0, 1 - root.p * 3)
            visible: opacity > 0
        }

        // ── Open: the card (one panel after another, in a column) ───────
        ColumnLayout {
            id: card
            x: 18
            y: 18 + root.stretchPx / 2      // stays in the middle while stretched
            width: root.cardWidth - 36      // fixed: no reflow while it grows
            spacing: 14
            opacity: Math.max(0, Math.min(1, (root.p - 0.35) / 0.65))   // in the last two thirds
            visible: opacity > 0

            ListView {
                id: pager
                Layout.preferredWidth: card.width
                Layout.preferredHeight: currentItem && currentItem.item ? currentItem.item.implicitHeight : 112
                Behavior on Layout.preferredHeight { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
                orientation: ListView.Horizontal
                snapMode: ListView.SnapOneItem
                highlightRangeMode: ListView.StrictlyEnforceRange
                highlightMoveDuration: 250
                clip: true
                interactive: !Events.editing        // no swiping away from the form
                model: root.pages
                currentIndex: root.page
                onCurrentIndexChanged: root.page = currentIndex
                delegate: Loader {
                    required property var modelData
                    required property int index
                    width: card.width
                    height: item ? item.implicitHeight : 0
                    sourceComponent: modelData.k === "date" ? datePage
                                   : modelData.k === "sys" ? sysPage
                                   : modelData.k === "notif" ? notifPage
                                   : modelData.k === "github" ? githubPage : wallPage
                    property int wallStart: modelData.start || 0
                }
            }
            // which page: a dot each
            Row {
                Layout.alignment: Qt.AlignHCenter
                spacing: 7
                Repeater {
                    model: root.pages.length
                    Rectangle {
                        required property int index
                        anchors.verticalCenter: parent.verticalCenter
                        width: index === pager.currentIndex ? Theme.hue(22, 16) : Theme.hue(8, 6); height: Theme.hue(2, 6); radius: Theme.r(3)
                        color: index === pager.currentIndex ? Theme.hue(Theme.orange, Theme.fg) : Theme.pick("#444444", "#b8b8b8")
                        Behavior on width { NumberAnimation { duration: 200 } }
                    }
                }
            }
        }
    }

    // "negro": the orange corners close on the card as it finishes opening
    Corners {
        x: capsule.x; y: capsule.y; width: capsule.width; height: capsule.height
        radius: capsule.radius
        readonly property real near: Math.max(0, Math.min(1, (root.p - 0.6) / 0.4))
        gap: 3 + 13 * (1 - near)
        opacity: near
        visible: opacity > 0
    }

    Component { id: datePage; DatePage { viewWidth: card.width } }
    Component { id: sysPage; SysHtopView { sysState: sysInfo; viewWidth: card.width; viewHeight: 112 } }
    Component { id: notifPage; NotifPage { viewWidth: card.width; maxHeight: root.height * 0.6; locked: root.locked; onLeave: root.close()
                                           active: root.cardOpen && !!root.pages[root.page] && root.pages[root.page].k === "notif" } }
    Component { id: githubPage; GitHubView { viewWidth: card.width; maxHeight: root.height * 0.75; onLeave: root.close()
                                             active: root.cardOpen && !root.locked && !!root.pages[root.page] && root.pages[root.page].k === "github" } }
    Component { id: wallPage; WallpaperPage { files: wallFiles; viewWidth: card.width; start: parent ? parent.wallStart : 0 } }

    // a drag whose "let go" got lost (touch grab taken away): never stay
    // half open
    Timer {
        interval: 700; repeat: true
        running: !root.dragging && !springOpen.running && !easeClose.running
                 && root.progress > 0.001 && Math.abs(root.progress - 1) > 0.002
        onTriggered: root.progress > 0.5 ? root.open() : root.close()
    }

    // ── System state, polled only while the card is open ────────────────
    SysInfo {
        id: sysInfo
        active: root.cardOpen && root.pages[root.page] !== undefined && root.pages[root.page].k === "sys"
    }
}
