// The island: at rest a circle with an orange line, between the clock and the icons
// (StatusBar.qml), the three in the middle of the screen. Pulled down with the
// finger (or to the right) it first grows long, pushing both aside, into a
// capsule (`pill` 0..1, the first `pillPull` px), and then the capsule opens
// into the card (`progress`), on the page seen last. Let go as a capsule it
// stays so (`stays`), also after opening and closing the card, until it is
// pushed back (to the left or up) into the circle.
// Over the lock screen it is the same circle in the same place, so nothing moves on unlocking; there only
// with a notice or a song (`lockNews`). It is meant to become a control centre for
// the open apps; for now it opens into a black card with the system view of
// the laptop's island (SysHtopView: an htop-like header, text only) and the
// notices, GitHub and wallpapers (the calendar opens from the clock: ClockCard.qml). More panels go into the card's column; `mode` picks the one
// shown: "sys" (the default) or "wallpaper" (WallpaperPage.qml, opened
// from the quick settings or `qs ipc call island wallpapers`). Back to
// "sys" once closed.
//
// It moves as one mass (`mass`). It follows the finger, like the quick settings: `progress` goes 0
// (closed) .. 1 (open) and drives its size, place, corners and fades.
// Pulled past open it stretches downwards like a rubber band; let go, it
// goes on to open (with a little bounce) or closed, with the speed it had. Open, a drag up anywhere (card or screen)
// closes it the same way. A tap opens it, a tap outside closes it.
// With a song playing in Lemon (Media.qml) the circle shows a sample that keeps changing shape (Spectrum.qml; the
// capsule, the title too), and a tap grows it only a little, into a small player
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
    // Unlocking (IPC "island leaving", from nx769j-greeter as it starts to blur):
    // with the bar hidden it goes, as in the session, before
    // that is seen. Only the look: `locked` still says what it may do.
    property bool leaving: false
    readonly property bool lockLook: locked && !leaving
    // Locked, it is there only with something to say: a notice (those NotifPage
    // lists there) or the song. Else it fades away, and comes back on unlocking
    readonly property bool lockNews: Media.shown || Notifs.list.values.some(n => !Notifs.isCall(n) && !(n.hints && n.hints["x-nx769j-updates"]))
    readonly property bool lockEmpty: lockLook && !lockNews && !expanded
    property real lockK: lockEmpty ? 0 : 1
    Behavior on lockK { NumberAnimation { duration: Theme.animNormal; easing.type: Easing.OutCubic } }
    function leave() { if (locked) { close(); leaving = true; leaveEnd.restart() } }
    Timer { id: leaveEnd; interval: 5000; onTriggered: root.leaving = false }     // still locked: it went wrong
    onLockedChanged: {
        close()
        leaving = false
        if (locked) stays = false       // back from the lock screen as a circle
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
    readonly property bool expanded: cardOpen || miniOpen || clock.shown     // the card, the small player or the calendar
    // the small player: 0 closed .. 1 open (past 1 while it bounces)
    property bool miniOpen: false
    property real mini: 0
    readonly property real m: Math.max(0, Math.min(1, mini))
    function openMini() {
        if (!Media.shown) return
        clock.close()
        miniOpen = true
        mass.wake()
    }
    function closeMini() {
        if (!miniOpen) return
        miniOpen = false
        mass.wake()
    }
    Binding { target: Media; property: "held"; value: root.miniOpen }
    Binding { target: Theme; property: "islandCard"; value: root.cardOpen || clock.shown }
    Binding { target: Theme; property: "islandEnd"; value: root.eR < 40 ? Theme.islandMid + Theme.islandDot / 2 : root.eR }
    Binding { target: Theme; property: "islandStart"; value: root.eR < 40 ? Theme.islandMid - Theme.islandDot / 2 : root.eL }
    Connections {
        target: Media
        function onShownChanged() { if (!Media.shown) root.closeMini() }    // Lemon closed
    }
    readonly property real p: Math.max(0, Math.min(1, progress))   // the morph, 0..1
    readonly property real stretchPx: Math.max(0, progress - 1) * 220

    // circle 0 .. 1 long capsule
    property real pill: 0
    readonly property int pillPull: 90          // finger px from the circle to the capsule

    // ── One mass ────────────────────────────────────────────────────────
    // Nothing here is a chain of animations: the finger or open() / close()
    // only say where to go, and every frame each value moves there from where
    // it is with the speed it has. So a change of mind half way (or from one
    // shape to the next) never stops or starts again. On top, each edge of the
    // capsule has its own spring: the lower one is quick, with the finger, the
    // sides come behind and get thinner while it is pulled, like dough.
    property bool wantOpen: false
    property bool stays: false          // at rest: a long capsule, not the circle
    onStaysChanged: mass.wake()
    Binding { target: Theme; property: "islandStays"; value: root.stays }
    property real eL: 0; property real eR: 0; property real eT: 0; property real eB: 0    // the edges as drawn
    onGLChanged: mass.wake()
    onGRChanged: mass.wake()
    onGTChanged: mass.wake()
    onGBChanged: mass.wake()
    FrameAnimation {
        id: mass
        property var v: ({ progress: 0, pill: 0, mini: 0, eL: 0, eR: 0, eT: 0, eB: 0 })
        property bool placed: false
        property real lastP: 0
        property real lastPill: 0
        function wake() { if (!running) { lastP = root.progress; lastPill = root.pill; start() } }
        // one step of a spring: w its speed, z its damping (1: no bounce)
        function pull(o, k, to, w, z, dt) {
            v[k] += (w * w * (to - o[k]) - 2 * z * w * v[k]) * dt
            o[k] += v[k] * dt
        }
        function near(k, to, d) { return Math.abs(root[k] - to) < d && Math.abs(v[k]) < d * 20 }
        onTriggered: {
            if (root.width < 100) return
            if (!placed) {          // the first time: there at once
                root.eL = root.gL; root.eR = root.gR; root.eT = root.gT; root.eB = root.gB
                placed = true
            }
            const time = Math.min(0.04, Math.max(0.001, frameTime))
            const n = Math.ceil(time / 0.004), dt = time / n
            const o = { progress: root.progress, pill: root.pill, mini: root.mini }
            const open = root.wantOpen
            if (root.dragging) {    // the finger moves them: keep its speed for the release
                v.progress += (Math.max(-9, Math.min(9, (o.progress - lastP) / time)) - v.progress) * 0.35
                v.pill += (Math.max(-9, Math.min(9, (o.pill - lastPill) / time)) - v.pill) * 0.35
            }
            for (let i = 0; i < n; i++) {
                if (!root.dragging) {
                    pull(o, "progress", open ? 1 : 0, open ? 17 : 16, open ? 0.74 : 1, dt)
                    if (o.progress < 0) { o.progress = 0; v.progress = 0 }
                    // closing, it is a capsule again before it is a circle
                    pull(o, "pill", open || root.stays || o.progress > 0.3 ? 1 : 0, 15, 0.9, dt)
                }
                pull(o, "mini", root.miniOpen ? 1 : 0, 17, root.miniOpen ? 0.7 : 1, dt)
                if (o.mini < 0) { o.mini = 0; v.mini = 0 }
            }
            root.progress = o.progress; root.pill = Math.max(0, Math.min(1, o.pill)); root.mini = o.mini
            lastP = root.progress; lastPill = root.pill
            // the edges, after the shape those say
            const e = { eL: root.eL, eR: root.eR, eT: root.eT, eB: root.eB }
            for (let i = 0; i < n; i++) {
                const thin = Math.max(-8, Math.min(14, v.eB * 0.007))
                pull(e, "eL", root.gL + thin, 30, 0.72, dt)
                pull(e, "eR", root.gR - thin, 34, 0.68, dt)
                pull(e, "eT", root.gT, 40, 0.9, dt)
                pull(e, "eB", root.gB, 46, 0.8, dt)
            }
            root.eL = e.eL; root.eR = e.eR; root.eT = e.eT; root.eB = e.eB
            if (!root.dragging && near("progress", open ? 1 : 0, 0.001) && near("pill", open || root.stays ? 1 : 0, 0.002)
                && near("mini", root.miniOpen ? 1 : 0, 0.001) && near("eL", root.gL, 0.2) && near("eR", root.gR, 0.2)
                && near("eT", root.gT, 0.2) && near("eB", root.gB, 0.2)) {
                root.progress = open ? 1 : 0; root.pill = open || root.stays ? 1 : 0; root.mini = root.miniOpen ? 1 : 0
                root.eL = root.gL; root.eR = root.gR; root.eT = root.gT; root.eB = root.gB
                v = { progress: 0, pill: 0, mini: 0, eL: 0, eR: 0, eT: 0, eB: 0 }
                stop()
            }
        }
    }
    // pages, swiped sideways: system, notices, GitHub, then the wallpapers 8 by 8
    property int page: 0                       // the last one seen: reopens there
    readonly property var pages: {
        if (locked) return [{ k: "notif" }]
        const p = [{ k: "sys" }, { k: "notif" }, { k: "github" }]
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
    readonly property real showK: expanded || lockLook ? 1 : Math.max(showP, bell)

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

    function open()   { clock.close(); closeMini(); wantOpen = true; mass.wake() }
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
    function close()  { clock.close(); closeMini(); wantOpen = false; mass.wake() }
    function toggle() { wantOpen ? close() : open() }

    // ── Dragging: finger px <-> progress ────────────────────────────────
    readonly property real openDistance: Math.max(120, openHeight - compactHeight)
    property real _from: 0
    property real _lastDy: 0
    property real _way: 0           // px pulled from the circle
    property real _peak: 0          // the furthest it was pulled
    // max(0, x), but round at the corner: one shape flows into the next
    function soft(x, w) { return x <= -w ? 0 : x >= w ? x : (x + w) * (x + w) / (4 * w) }
    function dragStart() {
        // the small player has no circle to come from
        if (miniOpen || progress > 0.001) pill = 1
        // the way done so far, in px: circle to capsule, then to the card
        _from = pill * pillPull + Math.min(1, progress) * openDistance
        _way = _from
        _lastDy = 0; _peak = 0
        dragging = true
        mass.wake()
    }
    function dragMove(dy, dx) {
        _lastDy = dy
        // sideways only makes the capsule, or (to the left) takes it back:
        // its end goes with the finger (it grows as much on the other side)
        const side = Math.max(stays ? -1 : 0, Math.min(stays ? 0 : 1, 2 * (dx || 0) / (Theme.islandLong - Theme.islandDot))) * pillPull
        const way = _from + dy + side
        _way = way
        _peak = Math.max(_peak, way)
        if (!miniOpen) pill = stays ? Math.max(0, Math.min(1, way / pillPull)) : Math.max(0, 1 - soft(1 - way / pillPull, 0.25))
        const raw = soft(way - pillPull, 34) / openDistance
        if (raw <= 1) { progress = Math.max(0, raw); return }
        const over = raw - 1            // rubber band past open
        progress = 1 + 0.25 * (1 - 1 / (1 + 2.5 * over))
    }
    function dragEnd() {
        if (!dragging) return
        dragging = false
        // far enough in the direction pulled: go on; less: back
        if (progress >= 1) open()
        else if (gripDrag.fromCircle) {
            // pulled down past the capsule: the card, unless it was being
            // taken back; else it stays a capsule, or goes back to the circle
            if (_way > pillPull + 40 && _peak - _way < 40) { open(); return }
            stays = !locked && !Theme.side && _way > pillPull * (stays ? 0.7 : 0.5)
            close()
        }
        else if (_lastDy > 0) progress > 0.15 ? open() : close()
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
    mask: Region { item: root.expanded ? scrim : (root.lockEmpty || (Status.barHidden || root.onBar) && !root.locked ? noInput : capsuleHit)
                   Region { item: clock.hit } }
    Item { id: noInput; width: 0; height: 0 }
    // Closed, the finger goes to this one, a bit bigger than the circle.
    // Once it drags the card is "open", but the drag must stay here.
    Item {
        id: capsuleHit
        z: 1
        readonly property bool line: Theme.side && !root.locked
        x: line ? root.lineX - width / 2 : capsule.x - 8; y: 0
        width: line ? 110 : capsule.width + 16; height: line ? Theme.barHeight + 6 : capsule.y + capsule.height + 8
        // letting go of a drag over the capsule also came as a tap
        TapHandler { enabled: !root.expanded
                     onTapped: if (Date.now() - gripDrag.ended > 150) { Media.shown ? root.openMini() : root.open() }
                     onLongPressed: if (!root.locked && !Media.shown && Crypto.inIsland) Crypto.open(Crypto.inIsland) }
        DragHandler {
            id: gripDrag
            property bool fromCircle: false
            property double ended: 0
            enabled: !root.expanded || active
            target: null
            dragThreshold: 6
            grabPermissions: PointerHandler.CanTakeOverFromAnything
            onActiveChanged: {
                if (active) { fromCircle = true; root.dragStart() }
                else { ended = Date.now(); root.dragEnd(); fromCircle = false }
            }
            onActiveTranslationChanged: if (active) root.dragMove(activeTranslation.y, fromCircle ? activeTranslation.x : 0)
        }
    }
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
        opacity: 0.45 * Math.max(root.p, clock.p)
        // Pointer handlers under the card get its taps too: close only
        // when the tap is outside the card.
        TapHandler {
            enabled: root.expanded && !root.dragging
            onTapped: eventPoint => {
                const p = scrim.mapToItem(capsule, eventPoint.position)
                if (clock.shown ? !clock.holds(scrim, eventPoint.position) : !capsule.contains(p)) root.close()
            }
        }
        DragHandler {
            enabled: clock.shown ? clock.wantOpen : root.cardOpen && !gripDrag.active
            grabPermissions: root.dragGrab
            target: null
            xAxis.enabled: clock.shown && clock.onBar
            yAxis.enabled: !(clock.shown && clock.onBar)
            dragThreshold: 8
            onActiveChanged: { const o = clock.shown ? clock : root; active ? o.dragStart() : o.dragEnd() }
            onActiveTranslationChanged: if (active) clock.shown ? clock.dragMove(clock.along(activeTranslation)) : root.dragMove(activeTranslation.y)
        }
    }

    // ── The capsule ─────────────────────────────────────────────────────

    readonly property int cardWidth: width - 16 - Theme.sideW      // noctara: beside its bar
    // closed: size and place in Theme (islandWidth / Height / Shift)
    readonly property int compactHeight: Theme.islandHeight
    // the capsule. "negro": short, but for a song or a price
    // "noctara": no circle, only a line (sideLine) in the top strip; with the bar
    // unfolded on the left the line is in it, and the card comes out from there
    readonly property bool onBar: Theme.side && Theme.sideK > 0.5
    readonly property real lineX: (Theme.sideWidth + Theme.barIconsX) / 2
    readonly property bool bare: (Theme.name === "negro" || Theme.side) && !Media.shown && !Crypto.inIsland
    readonly property int restWidth: bare ? Theme.islandShort : Theme.islandWidth
    property real pillWidth: restWidth
    Behavior on pillWidth { NumberAnimation { duration: Theme.animNormal; easing.type: Easing.OutCubic } }
    // a pinned price is there to be read: a capsule next to the clock
    property real priced: Crypto.inIsland && !Media.shown ? 1 : 0
    Behavior on priced { NumberAnimation { duration: Theme.animNormal; easing.type: Easing.OutCubic } }
    // how much of a capsule it is
    readonly property real shape: Math.max(pill, bell, priced)
    property real restMid: Theme.islandMid
    Behavior on restMid { NumberAnimation { duration: Theme.animNormal; easing.type: Easing.OutCubic } }
    readonly property real compactWidth:
        Theme.islandDot + Math.max((Theme.islandLong - Theme.islandDot) * pill,
                                     (Math.min(pillWidth, Theme.islandLong) - Theme.islandDot) * Math.max(bell, priced))
    readonly property real compactH: Theme.islandDot + (compactHeight - Theme.islandDot) * shape
    // it grows to both sides: the clock and the icons make way (StatusBar.qml)
    readonly property real compactX: Theme.side ? (lockLook ? width / 2 : onBar ? 3 + compactWidth / 2 : lineX) : restMid
    readonly property real compactY: Theme.side ? (onBar && !lockLook ? Theme.sideLineY : lockLook ? 6 : -2) : Theme.barTop + (Theme.barHeight - Theme.barTop - compactH) / 2
    readonly property real openHeight: card.implicitHeight + 36
    function mix(a, b) { return a + (b - a) * root.p }
    // what the card grows from: the capsule or the small player
    function base(a, b) { return a + (b - a) * root.mini }
    readonly property real miniHeight: player.implicitHeight + 32

    // where the edges go (mass)
    readonly property real gW: mix(base(compactWidth, cardWidth), cardWidth) + stretchPx * 0.06
    readonly property real gMid: mix(base(compactX, (width + Theme.sideW) / 2), (width + Theme.sideW) / 2)
    readonly property real gL: gMid - gW / 2
    readonly property real gR: gMid + gW / 2
    readonly property real gT: mix(base(compactY, 8), 8)
    readonly property real gB: gT + mix(base(compactH, miniHeight), openHeight) + stretchPx

    Rectangle {     // neo: its hard shadow (a child would be clipped)
        visible: Theme.hard && capsule.visible
        opacity: capsule.opacity
        x: capsule.x + off; y: capsule.y + off
        readonly property real off: root.mix(4, 6)
        width: capsule.width; height: capsule.height
        color: Theme.sd(Theme.sShadow, Theme.ink)
        transform: Scale {
            origin.x: capsule.width / 2
            xScale: 0.35 + 0.65 * root.showK
            yScale: 0.55 + 0.45 * root.showK
        }
    }
    Rectangle {
        id: capsule
        x: root.eL
        y: root.eT
        width: Math.max(20, root.eR - root.eL)
        height: Math.max(20, root.eB - root.eT)
        radius: Theme.r(root.mix(root.base(root.compactH / 2, 34), 40))
        // "negro": the tone of the quick settings; the others, closed, the colour of the
        // bar's pills and black as it opens; neo: white
        readonly property real dark: Theme.side ? 0 : Math.max(0, Math.min(1, Math.max(root.p, root.m) * 2))
        color: Theme.name === "negro" ? Theme.frost : !Theme.neo ? Qt.rgba(Theme.barPill.r * (1 - dark), Theme.barPill.g * (1 - dark), Theme.barPill.b * (1 - dark), 1) : root.expanded ? Theme.qsPanel : Theme.islandBack
        Behavior on color { enabled: Theme.neo; ColorAnimation { duration: 180 } }
        border { width: Theme.name === "negro" ? 1 : Theme.hue(1, Theme.line(0)); color: Theme.name === "negro" ? Theme.hair : Theme.hue(Qt.rgba(1, 1, 1, 0.3 * root.p), Theme.ink) }
        visible: opacity > 0        // also with an app fullscreen (user request)
        opacity: Math.max(root.lockK, root.bell) * (Theme.side && !root.lockLook ? Math.max(root.bell, Math.min(1, Math.max(root.p, root.m, root.pill) * 4))     // closed: only sideLine
               : root.expanded || root.lockLook ? 1 : Math.min(1, root.showK * 2.5) * Status.barOpacity)   // quick settings coming down
        transform: Scale {
            origin.x: capsule.width / 2
            origin.y: 0               // grows down from the top edge
            xScale: 0.35 + 0.65 * root.showK
            yScale: 0.55 + 0.45 * root.showK
        }
        clip: true

        DragHandler {       // open; closed: capsuleHit
            enabled: root.expanded && !gripDrag.active
            grabPermissions: root.dragGrab
            target: null
            xAxis.enabled: false
            dragThreshold: 6
            onActiveChanged: active ? root.dragStart() : root.dragEnd()
            onActiveTranslationChanged: if (active) root.dragMove(activeTranslation.y)
        }

        // Closed: the song playing, its wave in the circle and the title
        // too in the capsule.
        Row {
            x: 5 + 4 * root.shape
            anchors.verticalCenter: parent.verticalCenter
            spacing: 9
            opacity: Media.shown ? Math.max(0, 1 - Math.max(root.m, root.p, root.bell) * 3) : 0
            visible: opacity > 0
            Behavior on opacity { enabled: !root.expanded; NumberAnimation { duration: Theme.animNormal } }
            Item { width: 30; height: 30; Spectrum { anchors.centerIn: parent; active: capsule.opacity > 0 } }
            Label {
                opacity: Math.max(0, root.shape * 2 - 1)
                width: Math.max(0, Math.min(Theme.islandWidth, Theme.islandLong) - 30 - 9 - 9 - 16)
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

        // Closed, nothing to say: a line ("negro": orange)
        Rectangle {
            anchors.centerIn: parent
            width: 18 + 10 * root.shape; height: 2.5; radius: height / 2
            color: Theme.name === "negro" || Theme.side ? Theme.orange : Theme.fg
            opacity: !Media.shown && !Crypto.inIsland ? Math.max(0, 1 - Math.max(root.m, root.p, root.bell) * 3) : 0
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
            // in the middle of the mass, and growing with it
            x: (capsule.width - width) / 2
            y: 18 + root.stretchPx / 2
            scale: Math.min(1, capsule.width / root.cardWidth)     // never cut at the sides
            transformOrigin: Item.Top
            width: root.cardWidth - 36      // fixed: no reflow while it grows
            spacing: 14
            opacity: Math.max(0, Math.min(1, (root.p - 0.2) / 0.6))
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
                    sourceComponent: modelData.k === "sys" ? sysPage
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

    Rectangle {
        id: sideLine
        visible: Theme.side && !root.locked && !root.onBar && opacity > 0
        opacity: Math.max(0, 1 - capsule.opacity * 2) * Status.barOpacity * Math.min(1, root.showP)
        x: root.lineX - width / 2; y: (Theme.barHeight - height) / 2
        width: 44; height: 4
        color: Theme.sAccent        // as the time
    }

    // the calendar, out of the clock's pill
    ClockCard {
        id: clock
        z: 2
        allowed: !root.locked && !Status.barHidden
        onOpening: { root.closeMini(); root.wantOpen = false; mass.wake() }
    }
    function openCalendar() { if (clock.allowed) clock.open() }

    Component { id: sysPage; SysHtopView { sysState: sysInfo; viewWidth: card.width; viewHeight: 112 } }
    Component { id: notifPage; NotifPage { viewWidth: card.width; maxHeight: root.height * 0.6; locked: root.locked; onLeave: root.close()
                                           active: root.cardOpen && !!root.pages[root.page] && root.pages[root.page].k === "notif" } }
    Component { id: githubPage; GitHubView { viewWidth: card.width; maxHeight: root.height * 0.75; onLeave: root.close()
                                             active: root.cardOpen && !root.locked && !!root.pages[root.page] && root.pages[root.page].k === "github" } }
    Component { id: wallPage; WallpaperPage { files: wallFiles; viewWidth: card.width; start: parent ? parent.wallStart : 0 } }

    // ── System state, polled only while the card is open ────────────────
    SysInfo {
        id: sysInfo
        active: root.cardOpen && root.pages[root.page] !== undefined && root.pages[root.page].k === "sys"
    }
}
