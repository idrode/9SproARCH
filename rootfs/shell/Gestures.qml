// Edge gestures, Android style. One full-screen transparent overlay whose
// input mask is only the edge strips, so the rest of the screen goes to the
// windows; the feedback (pill, back membrane) is drawn anywhere on it.
//
//   bottom edge, short quick flick up  with an app open: minimises it (to an
//                                      empty workspace, the app stays open)
//   bottom edge, long or held swipe .. workspace overview (ScrollOverview,
//                                      the laptop's plugin; touch inside it:
//                                      drag scrolls, tap opens, hold+drag moves)
//   bottom-left corner, swipe up ..... new workspace (first empty one)
//   bottom edge, up then sideways .... without letting go: every scrubStep
//                                      px left / right focuses the window on
//                                      that side (the columns scroll to show
//                                      it); let go, you stay there (no
//                                      overview)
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
    }

    // ── Actions ─────────────────────────────────────────────────────────
    function home() {
        island.close()
        panel.close()
        drawer.close()
        recents.close()
        if (Status.keyboardShown) Status.setKeyboard(false)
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
            if (id > 0) Hyprland.dispatch("hl.dsp.focus({ workspace = " + id + " })")
        }
        Hyprland.dispatch('hl.plugin.scrolloverview.overview("toggle all")')
    }

    // The same swipe started on the dock (Dock.qml hands it over): px moved
    // sideways and up since the press. No corner there.
    function swipeBegin()      { bottomZone.begin(0) }
    function swipeMove(dx, up) { bottomZone.follow(dx, up) }
    function swipeEnd()        { bottomZone.finish() }
    function swipeCancel()     { bottomZone.swiping = false }

    // ── Minimise: the app's picture shrinks into its icon ────────────────
    // into the dock's or the home screen's; with none, away to the bottom
    function iconOf(appId) {
        const low = appId.toLowerCase()
        const found = DesktopEntries.heuristicLookup(appId)
        const same = DesktopEntries.applications.values.filter(e => e.id.toLowerCase() === low
                                                              || (e.startupClass || "").toLowerCase() === low)
        const ids = [appId].concat(same.map(e => e.id), found ? [found.id] : [])
        let spot = DockApps.homeDock ? DockApps.homeDock.iconSpot(ids) : null
        if (!spot && DockApps.home) spot = DockApps.home.iconSpot(ids)
        const entry = same[0] || found
        return spot ? { x: spot.x, y: spot.y, s: spot.s, icon: entry ? entry.icon : "" } : null
    }
    function minimise() {
        const t = ToplevelManager.activeToplevel
        if (!t) { home(); return }
        const o = Hyprland.activeToplevel ? Hyprland.activeToplevel.lastIpcObject : null
        mini.from = o && o.at && o.size ? Qt.rect(o.at[0], o.at[1], o.size[0], o.size[1])
                    : Qt.rect(0, Theme.barHeight, width, height - Theme.barHeight - Theme.navHeight)
        const to = iconOf(t.appId || "")
        mini.icon = to ? to.icon : ""
        mini.to = to ? Qt.rect(to.x - to.s / 2, to.y - to.s / 2, to.s, to.s)
                     : Qt.rect((width - mini.from.width * 0.18) / 2, height - mini.from.height * 0.18,
                               mini.from.width * 0.18, mini.from.height * 0.18)
        mini.p = 0
        mini.shown = false
        mini.source = null
        mini.source = t
        miniWait.restart()      // no picture: minimise all the same
    }
    Timer { id: miniWait; interval: 250; onTriggered: { mini.source = null; root.home() } }

    Item {
        id: mini
        property var source: null
        property bool shown: false
        property rect from
        property rect to
        property string icon: ""
        property real p: 0          // time, 0 the window .. 1 on its icon, at a steady pace
        // each measure takes its own curve from it, as the quick settings'
        // panels do: a soft landing, a little past and back (more in the way
        // than in the size, which would turn tiny)
        function back(s) { const u = p - 1; return 1 + (s + 1) * u * u * u + s * u * u }
        readonly property real way: back(0.7)
        readonly property real size: back(0.3)
        readonly property real near: Math.max(0, Math.min(1, size))     // how much of an icon it is
        function mix(a, b, k) { return a + (b - a) * k }
        readonly property real w: mix(from.width, to.width, size)
        readonly property real h: mix(from.height, to.height, size)
        readonly property real cx: mix(from.x + from.width / 2, to.x + to.width / 2, way)
        readonly property real cy: mix(from.y + from.height / 2, to.y + to.height / 2, way)
        anchors.fill: parent
        visible: source !== null
        // on an icon it turns into it and only fades once there
        opacity: !shown ? 0 : icon !== "" ? Math.min(1, (1 - p) / 0.12) : p < 0.65 ? 1 : (1 - p) / 0.35

        // the picture keeps its size and is only scaled: nothing is drawn
        // again on the way
        ClippingRectangle {
            id: card
            // the icon takes over: the tall picture does not show behind it
            opacity: mini.icon !== "" ? 1 - Math.max(0, Math.min(1, (mini.near - 0.68) / 0.24)) : 1
            readonly property real sx: mini.w / Math.max(1, width)
            readonly property real sy: mini.h / Math.max(1, height)
            width: mini.from.width
            height: mini.from.height
            x: mini.cx - width / 2
            y: mini.cy - height / 2
            transform: Scale { origin.x: card.width / 2; origin.y: card.height / 2; xScale: card.sx; yScale: card.sy }
            radius: mini.near * 0.2237 * Math.min(mini.w, mini.h) / Math.max(0.05, Math.sqrt(sx * sy))
            color: "transparent"
            ScreencopyView {
                anchors.fill: parent
                captureSource: mini.source
                live: false
                onHasContentChanged: if (hasContent && miniWait.running) {
                    miniWait.stop()
                    mini.shown = true
                    Qt.callLater(() => { root.home(); shrink.restart() })
                }
            }
        }
        AppIcon {
            id: badge
            implicitWidth: Math.max(1, mini.to.width)
            icon: mini.icon
            x: mini.cx - width / 2
            y: mini.cy - height / 2
            scale: Math.min(mini.w, mini.h) / width
            visible: mini.icon !== "" && opacity > 0
            opacity: Math.max(0, Math.min(1, (mini.near - 0.55) / 0.35))
        }
        NumberAnimation {
            id: shrink
            target: mini; property: "p"; from: 0; to: 1
            duration: 460; easing.type: Easing.Linear
            onFinished: { mini.shown = false; mini.source = null }
        }
    }


    // an app on the shown workspace
    function appOpen() {
        const ws = Hyprland.focusedWorkspace
        return !!(ws && ws.toplevels && ws.toplevels.values.length > 0)
    }

    // ── Bottom edge ─────────────────────────────────────────────────────
    readonly property int homeDistance: 40      // px up to count as a swipe
    readonly property real cornerShare: 0.18    // left part = new workspace
    readonly property int scrubStep: 80         // px sideways per window
    // a swipe up shorter than this and quicker than that only minimises
    readonly property int longDistance: 200
    readonly property int quickTime: 350        // ms

    Item {
        id: bottomZone
        // With an app fullscreen the whole bottom edge goes to the app (the
        // swipe up was not recognised there; user's choice 2026-12-13): only
        // the two finger swipe sideways (PhoneTouch) walks the apps.
        readonly property real side: 0
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        height: root.suspended || Theme.appFullscreen ? 0 : Theme.navHeight

        property int corner: 0      // -1 left (new workspace), 0 elsewhere
        property real travel: 0     // px moved up (kept after release)
        property real dx: 0         // px moved sideways
        property bool scrubbing: false  // went up, then sideways: walking the windows
        property int scrubbed: 0    // windows walked (net, + = right)
        property real anchorX: 0    // dx of the last step

        property bool swiping: false    // a swipe going on, from here or from the dock
        property bool walked: false     // a scrub step was made
        property double started: 0      // ms, when the swipe began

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
            dx = 0
            scrubbing = false
            scrubbed = 0
            walked = false
            swiping = true
            started = Date.now()
            Hyprland.refreshToplevels()     // where the window is, for minimise()
        }
        function follow(x, y) {
            travel = y
            dx = x
            scrub()
        }
        function finish() {
            if (!swiping) return
            swiping = false
            console.log('DBGSWIPE travel', travel, 'dx', dx, 'scrub', scrubbing, 'walked', walked, 'corner', corner, 'side', side)
            // Walked to a window: stay there. A slanted swipe that never
            // reached the first step is still a swipe up.
            if (walked || travel <= root.homeDistance) return
            if (corner === -1) root.home()
            else if (travel < root.longDistance && Date.now() - started < root.quickTime && root.appOpen())
                root.minimise()
            else root.overview()
        }

        // Up past homeDistance first, then each scrubStep px sideways moves
        // the focus one window that way.
        function scrub() {
            if (corner !== 0) return
            if (!scrubbing) {
                if (travel < root.homeDistance || Math.abs(dx) < root.scrubStep / 2) return
                scrubbing = true
                anchorX = 0
                root.dock.hide()
            }
            while (dx - anchorX >= root.scrubStep) { step(1); anchorX += root.scrubStep }
            while (anchorX - dx >= root.scrubStep) { step(-1); anchorX -= root.scrubStep }
        }
        function step(dir) {
            scrubbed += dir
            walked = true
            // the plugin's focuscolumn: also from a fullscreen app (Hyprland
            // keeps the focus there), the next app is made fullscreen
            Quickshell.execDetached(["hyprctl", "focuscolumn", dir > 0 ? "right" : "left"])
        }
    }

    // The pill: follows the finger up a little, as feedback.
    Rectangle {
        readonly property real lift: bottomZone.swiping ? Math.min(60, bottomZone.travel / 3) : 0
        // wider once the swipe is long enough for the overview
        width: bottomZone.corner !== 0 && bottomZone.swiping ? 40
               : bottomZone.scrubbing && bottomZone.swiping ? 60
               : bottomZone.swiping && bottomZone.travel > root.homeDistance ? 170 : 110
        height: Theme.pick(4, 5)
        radius: Theme.r(2)
        color: Theme.edge("#d0d0d0")
        opacity: root.suspended || Theme.appFullscreen ? 0 : 0.9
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
                  topMargin: Theme.barHeight; bottomMargin: Theme.navHeight + root.edgeClear }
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

    BackEdge { id: leftZone;  anchors.left: parent.left;   fromLeft: true }
    BackEdge { id: rightZone; anchors.right: parent.right; fromLeft: false }

    // The back membrane: a soft bulge that grows out of the edge under the
    // finger, stretches with resistance (rubber band) and, let go, springs
    // back into the edge like the quick settings card. All black.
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
            readonly property real x0: edge.fromLeft ? -2 : root.width + 2
            function px(v) { return x0 + sx * v }

            ShapePath {
                fillColor: "#000000"   // black, like the OLED around it
                strokeColor: "transparent"   // all black, no outline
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
