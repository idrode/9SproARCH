// Edge gestures, Android style. One full-screen transparent overlay whose
// input mask is only the edge strips, so the rest of the screen goes to the
// windows; the feedback (pill, back membrane) is drawn anywhere on it.
//
//   The bottom bar, only by where it starts and how far it goes, never by
//   how long it takes:
//   short swipe up ................... minimises the app (to an empty
//                                      workspace, the app stays open)
//   long swipe up, let go ............ workspace overview (ScrollOverview,
//                                      the laptop's plugin; touch inside it:
//                                      drag scrolls, tap opens, hold+drag moves)
//   left part, swipe up .............. new blank workspace (first empty one)
//   sideways ......................... the apps go with the finger, to the one
//                                      on that side (the plugin moves them,
//                                      PhoneTouch.cpp: hyprctl tape); let go,
//                                      the next one takes its place
//   A swipe that began upwards stays so, even if the thumb drifts sideways.
//   (the dock is no longer on this edge: two fingers up in the lower half
//   of the screen pin it, see Status.dockStep; the floating dock is only
//   reachable over IPC now, `qs ipc call gestures dock`)
//   left edge, swipe in .............. back: closes the island / recents /
//                                      keyboard, else sends XF86Back
//   right edge, swipe in ............. forward: sends XF86Forward (the
//                                      browser's next page)
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Widgets
import QtQuick
import QtQuick.Shapes

PanelWindow {
    id: root

    required property var island
    required property var panel     // quick settings
    required property var drawer    // app drawer
    required property var recents
    required property var dock      // the floating one
    readonly property bool suspended: island.expanded || panel.expanded || drawer.expanded
    // A game played with the thumbs on the screen (PhoneTouch.cpp, isTouchGame):
    // no back / forward strips on the sides while it is fullscreen.
    readonly property bool touchGame: Theme.appFullscreen && ToplevelManager.activeToplevel !== null
                                      && ToplevelManager.activeToplevel.appId === "Game-arm64"

    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "nx769j-gestures"
    TouchLog { name: "nx769j-gestures" }   // press log (TouchLog.qml)
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    mask: Region {
        item: bottomZone
        Region { item: leftZone }
        Region { item: rightZone }
        Region { item: root.suspended ? null : pullZone }
    }

    // The bar, right of the island: pulls the quick settings down. Here and not
    // in their own window, which is not there while they are closed.
    Item {
        id: pullZone
        anchors { top: parent.top; right: parent.right }
        width: parent.width - Theme.islandRight(parent.width)
        height: Status.islandOpen ? 0 : Status.barHidden ? Theme.edgePull : Theme.barHeight + 6
        QuickDrag { panel: root.panel }
    }

    // ── Actions ─────────────────────────────────────────────────────────
    function closeAll() {
        island.close()
        panel.close()
        drawer.close()
        recents.close()
        if (Status.keyboardShown) Status.setKeyboard(false)
    }
    function home() {
        closeAll()
        Status.newWorkspace()
    }
    function back() {
        if (island.expanded) { island.close(); return }
        if (panel.expanded)  { panel.back(); return }
        if (drawer.expanded) { drawer.close(); return }
        if (recents.shown)   { recents.close(); return }
        if (Status.keyboardShown) { Status.setKeyboard(false); return }
        Hyprland.dispatch('hl.dsp.send_shortcut({ mods = "", key = "XF86Back" })')
    }
    function forward() {
        Hyprland.dispatch('hl.dsp.send_shortcut({ mods = "", key = "XF86Forward" })')
    }
    function showRecents() { island.close(); panel.close(); recents.open() }
    function showDock() {
        island.close()
        panel.close()
        recents.close()
        // An empty workspace already shows the home dock (below the windows):
        // a second, floating one on top of it would just double it.
        const ws = Hyprland.focusedWorkspace
        if (ws && ws.toplevels && ws.toplevels.values.length === 0) return
        if (Status.dockPinned) return   // the pinned home dock is already there
        dock.show()
    }
    function overview() {
        dock.hide()
        island.close()
        panel.close()
        recents.close()
        if (Status.keyboardShown) Status.setKeyboard(false)
        // from an empty workspace (an app just minimised) it would open on
        // nothing: go back to the apps first
        if (!appOpen()) {
            const id = Status.lastAppWorkspace()
            if (id <= 0) return     // no app at all: it would only hide the home screen
            Hyprland.dispatch("hl.dsp.focus({ workspace = " + id + " })")
        }
        Hyprland.dispatch('hl.plugin.scrolloverview.overview("toggle all")')
    }

    // The same swipe started on the dock (Dock.qml hands it over): px moved
    // sideways and up since the press. No corner there.
    function swipePrepare()    { if (appOpen()) mini.prepare() }
    function swipeBegin()      { bottomZone.begin(0) }
    function swipeMove(dx, up) { bottomZone.follow(dx, up) }
    function swipeEnd()        { bottomZone.finish() }
    function swipeCancel()     { bottomZone.swiping = false; mini.cancel() }

    // ── Minimise (Minimise.qml): the app's picture into its icon ─────────
    // the dock's or the home screen's; null: it has none
    function iconOf(appId) {
        const low = appId.toLowerCase()
        const found = DesktopEntries.heuristicLookup(appId)
        const same = DesktopEntries.applications.values.filter(e => e.id.toLowerCase() === low
                                                              || (e.startupClass || "").toLowerCase() === low)
        const ids = [appId].concat(same.map(e => e.id), found ? [found.id] : [])
        const dockSpot = DockApps.homeDock ? DockApps.homeDock.iconSpot(ids) : null
        const spot = dockSpot || (DockApps.home ? DockApps.home.iconSpot(ids) : null)
        const entry = same[0] || found
        return spot ? { x: spot.x, y: spot.y, s: spot.s, ids: ids, home: !dockSpot, icon: entry ? entry.icon : "" } : null
    }
    // the home screen: an empty workspace, which is not one the user asked
    // for (the corner): the next app opens beside the others
    function goHome() {
        mini.giveUp()
        closeAll()
        Status.goHome()
    }
    function minimise(vx, vy) {
        if (!appOpen()) { goHome(); return }
        mini.fly(vx || 0, vy || 0)
    }
    readonly property real overviewScale: HyprSettings.num("plugin.scrolloverview.scale", 0.5)
    Minimise { id: mini; gestures: root }

    // an app on the shown workspace
    function appOpen() {
        const ws = Hyprland.focusedWorkspace
        return !!(ws && ws.toplevels && ws.toplevels.values.length > 0)
    }

    // another app beside the shown one, on the side a swipe of `dx` brings in
    function appBeside(dx) {
        const now = Hyprland.activeToplevel, ws = Hyprland.focusedWorkspace
        const at = t => t && t.lastIpcObject && t.lastIpcObject.at ? t.lastIpcObject.at[0] : NaN
        const x = at(now)
        if (!ws || isNaN(x)) return false
        return ws.toplevels.values.some(t => t !== now && !(t.lastIpcObject && t.lastIpcObject.floating)
                                             && (dx > 0 ? at(t) < x : at(t) > x))
    }

    // ── Bottom edge ─────────────────────────────────────────────────────
    readonly property int homeDistance: 28      // px up to count as a swipe
    readonly property real cornerShare: 0.25    // left part = new workspace
    readonly property int scrubStart: 14        // px sideways that make it a walk through the apps
    // up to here it minimises, from here on it is the overview (the pill
    // widens there); real short swipes measured 60 .. 210 px, long ones 250+
    readonly property int longDistance: 230
    readonly property int turnHeight: 60        // px up from which it no longer turns sideways

    Item {
        id: bottomZone
        // Over the lowest strip of the app, which reaches the bottom (NavBar.qml).
        readonly property real side: 0
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        height: root.suspended ? 0 : Theme.navHeight

        property int corner: 0      // -1 left (new workspace), 0 elsewhere
        property real travel: 0     // px moved up (kept after release)
        property real highest: 0    // the most it went up
        property real dx: 0         // px moved sideways
        property bool scrubbing: false  // went up, then sideways: walking the windows
        property bool lifted: false     // the app's picture goes with the finger

        property bool swiping: false    // a swipe going on, from here or from the dock
        property var track: []          // the last 90 ms, for the speed when it lifts
        function speed(k) {             // px/s
            const now = Date.now(), t = track.filter(s => now - s.t < 90)
            return t.length > 1 ? (t[t.length - 1][k] - t[0][k]) * 1000 / Math.max(16, now - t[0].t) : 0
        }

        PointHandler {      // only watches: it takes no touch from anyone
            onActiveChanged: if (active) root.swipePrepare(); else mini.unprepare()
        }
        DragHandler {
            id: up
            target: null
            dragThreshold: 6
            onActiveChanged: {
                if (active) {
                    const x = centroid.pressPosition.x
                    bottomZone.begin(bottomZone.side === 0 && x < bottomZone.width * root.cornerShare ? -1 : 0)
                } else bottomZone.finish()
            }
            // (Qt 6.12: "translation" stays 0, activeTranslation is the live one)
            onActiveTranslationChanged: if (active) bottomZone.follow(activeTranslation.x, -activeTranslation.y)
        }

        function begin(c) {
            corner = c
            travel = 0
            highest = 0
            dx = 0
            scrubbing = false
            lifted = false
            swiping = true
            track = []
            Hyprland.refreshToplevels()     // where the window is, for minimise()
        }
        function follow(x, y) {
            travel = y
            dx = x
            const now = Date.now()
            track = track.filter(s => now - s.t < 90).concat([{ t: now, x: x, y: y }])
            if (!scrubbing && !lifted) {
                // on the left part a thumb goes up in a curve: only clearly sideways
                if (corner === 0 ? Math.abs(x) >= root.scrubStart && Math.abs(x) > 1.2 * y
                                 : Math.abs(x) >= 3 * root.scrubStart && Math.abs(x) > 2 * y) scrub()
                else if (corner === 0 && y > 6) { lifted = true; if (root.appOpen()) mini.begin() }
            } else if (lifted && !scrubbing && y < root.turnHeight && highest < root.turnHeight
                       && Math.abs(x) >= root.scrubStart * 2 && Math.abs(x) > 1.2 * y) scrub()
            highest = Math.max(highest, y)
            if (lifted) mini.follow(y, x)
        }
        function finish() {
            if (!swiping) return
            swiping = false
            if (mini.rising && travel > root.homeDistance) { mini.turnBack(); return }
            if (scrubbing || travel <= root.homeDistance) { mini.cancel(); return }
            if (corner === -1) root.home()
            else if (travel < root.longDistance) {
                if (root.appOpen()) root.minimise(speed("x"), -speed("y"))
                else root.closeAll()        // already on an empty workspace
            } else { root.overview(); mini.toOverview() }
        }

        // From here on the plugin reads the finger by itself.
        function scrub() {
            if (!root.appOpen()) return
            corner = 0
            scrubbing = true
            mini.drop()
            root.dock.hide()
            Status.askHyprland("tape start " + Math.round(dx))
        }
    }

    // The pill: follows the finger up a little, as feedback. Any app may be under
    // it, light or dark: a thin edge of the opposite tone keeps it in sight;
    // "negro": the grey of the dock, with no edge (user request).
    Rectangle {
        readonly property real lift: bottomZone.swiping ? Math.min(60, bottomZone.travel / 3) : 0
        // wider once the swipe is long enough for the overview
        width: bottomZone.corner !== 0 && bottomZone.swiping ? 40
               : bottomZone.scrubbing && bottomZone.swiping ? 60
               : bottomZone.swiping && bottomZone.travel >= root.longDistance ? 190 : 110
        height: Theme.pick(4, 5)
        radius: Theme.r(2)
        color: Theme.name === "negro" ? Theme.frost : Theme.sd(Theme.sOrange, Theme.pick("#d0d0d0", Theme.cyan))
        Rectangle {
            visible: Theme.name !== "negro"
            z: -1
            anchors { fill: parent; margins: Theme.neo ? -2 : -1 }
            radius: Theme.r(3)
            color: Theme.side ? "#b3ffffff" : Theme.neo ? Theme.ink : "#80000000"
        }
        opacity: root.suspended ? 0 : Theme.name === "negro" ? 1 : 0.9
        // scrubbing: it slides with the finger, so the sideways move shows
        x: bottomZone.scrubbing && bottomZone.swiping
           ? Math.max(8, Math.min(parent.width - width - 8, (parent.width - width) / 2 + bottomZone.dx))
           : !bottomZone.swiping || bottomZone.corner === 0 ? (parent.width - width) / 2
           : bottomZone.corner === 1 ? parent.width - width - 18 : 18
        y: parent.height - Theme.navHeight / 2 - height / 2 - Math.max(0, lift)
        Behavior on y { enabled: !bottomZone.swiping; NumberAnimation { duration: Theme.animNormal; easing.type: Easing.OutCubic } }
        Behavior on width { NumberAnimation { duration: Theme.animFast } }
        Behavior on x { enabled: !(bottomZone.scrubbing && bottomZone.swiping); NumberAnimation { duration: Theme.animFast } }
    }

    // ── Side edges: back (left), forward (right) ─────────────────────────
    readonly property int backDistance: 60
    readonly property int edgeClear: 80         // px above the bottom bar with no edge strip

    component BackEdge: Item {
        id: edge
        property bool fromLeft: true
        readonly property real pull: drag.active ? Math.max(0, fromLeft ? drag.activeTranslation.x : -drag.activeTranslation.x) : 0
        readonly property real fingerY: drag.centroid.position.y + y
        width: root.suspended || root.touchGame ? 0 : Theme.edgeWidth
        anchors { top: parent.top; bottom: parent.bottom
                  // ends well above the bottom: the bottom corners are the
                  // apps' toolbar buttons (Firefox's menu)
                  topMargin: Theme.barHeight; bottomMargin: Theme.navHeight + root.edgeClear
                                + (Status.keyboardShown ? 370 : 0) }      // this window is over the keyboard: not on its keys
        DragHandler {
            id: drag
            target: null
            yAxis.enabled: false
            dragThreshold: 6
            onActiveChanged: {
                if (active) edge.lastPull = 0
                else if (edge.lastPull > root.backDistance) edge.fromLeft ? root.back() : root.forward()
            }
            onActiveTranslationChanged: if (active) edge.lastPull = edge.pull
        }
        property real lastPull: 0
    }

    BackEdge { id: leftZone;  anchors.left: parent.left; anchors.leftMargin: Theme.sideW; fromLeft: true }
    BackEdge { id: rightZone; anchors.right: parent.right; fromLeft: false }

    // The back membrane: a soft bulge that grows out of the edge under the
    // finger, stretches with resistance (rubber band) and, let go, springs
    // back into the edge like the quick settings card. In the colour of the closed
    // island. neo and noctara: a square slab with their line and hard shadow, and
    // an arrow, lit once letting go does it.
    Repeater {
        model: [leftZone, rightZone]
        Shape {
            id: mem
            required property var modelData
            readonly property var edge: modelData
            readonly property bool dragging: edge.pull > 0
            readonly property real maxDepth: 58
            // rubber band: grows fast at first, then ever slower
            function rubber(p) { return maxDepth * (1 - Math.exp(-p / 75)) }
            property real depth: 0      // how far it bulges out, px
            property real cy: 0         // its centre, follows the finger

            anchors.fill: parent
            visible: depth > 0.5
            preferredRendererType: Shape.CurveRenderer

            Connections {
                target: mem.edge
                function onPullChanged() {
                    if (mem.edge.pull <= 0) return
                    release.stop()
                    mem.depth = mem.rubber(mem.edge.pull)
                }
                function onFingerYChanged() {
                    if (mem.dragging || mem.depth < 1) mem.cy = mem.edge.fingerY
                }
            }
            onDraggingChanged: if (!dragging) release.restart()
            // back into the edge with a little wobble, like the panel's spring
            SpringAnimation { id: release; target: mem; property: "depth"; to: 0
                              spring: 4.5; damping: 0.32; epsilon: 0.3 }

            // the bell: wide and flat where it leaves the edge, round at the tip
            readonly property real d: Math.max(0, depth)
            readonly property real h: 170 + d * 2.2      // taller as it stretches
            readonly property real sx: edge.fromLeft ? 1 : -1
            readonly property real x0: edge.fromLeft ? Theme.sideW - 2 : root.width + 2
            function px(v) { return x0 + sx * v }

            Item {
                id: slab
                visible: Theme.flat
                x: mem.edge.fromLeft ? Theme.sideW : root.width - width
                y: mem.cy - height / 2
                width: mem.d; height: 116
                HardShadow { off: 5 }
                Rectangle {
                    anchors.fill: parent
                    color: Theme.barPill
                    border { width: Theme.line(1); color: Theme.edge(Theme.sLine) }
                }
                Icon {
                    anchors.centerIn: parent
                    visible: mem.d > 26
                    text: mem.edge.fromLeft ? "chevron_left" : "chevron_right"
                    font.pixelSize: 30
                    color: Theme.sd(Theme.sOrange, Theme.ink)
                    opacity: mem.edge.pull > root.backDistance ? 1 : 0.35
                    Behavior on opacity { NumberAnimation { duration: 100 } }
                }
            }
            ShapePath {
                fillColor: Theme.flat ? "transparent" : Theme.barPill
                strokeColor: Theme.flat ? "transparent" : "#4dffffff"      // as the cards: kitty has the same background
                strokeWidth: 1
                startX: mem.x0; startY: mem.cy - mem.h / 2
                PathCubic {
                    control1X: mem.x0;               control1Y: mem.cy - mem.h * 0.22
                    control2X: mem.px(mem.d + 2);     control2Y: mem.cy - mem.h * 0.24
                    x: mem.px(mem.d + 2);             y: mem.cy
                }
                PathCubic {
                    control1X: mem.px(mem.d + 2);     control1Y: mem.cy + mem.h * 0.24
                    control2X: mem.x0;               control2Y: mem.cy + mem.h * 0.22
                    x: mem.x0;                       y: mem.cy + mem.h / 2
                }
            }
        }
    }
}
