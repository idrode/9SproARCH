// The calendar (DatePage.qml), which opens out of the clock's pill in the
// status bar: pulled down with the finger, or with a tap. It moves like the
// island (Island.qml, `mass`): one spring for how open it is and one for each
// edge. It lives in the island's window, over it, so it needs none of its own;
// while it is seen the bar's own pill is hidden (Theme.clockOpen) and this one
// draws the clock.
// "noctara", its bar unfolded: it comes out of the clock in that (SideBar.qml), to
// the right, and is pushed back to the left.
import QtQuick

Item {
    id: root
    anchors.fill: parent

    property bool allowed: true             // not over the lock screen nor with the bar hidden
    signal opening()                        // the island must close
    property real progress: 0
    property bool dragging: false
    property bool wantOpen: false
    readonly property bool shown: progress > 0.001 || dragging || wantOpen
    readonly property bool resting: !shown && !mass.running
    readonly property real p: Math.max(0, Math.min(1, progress))
    readonly property bool onBar: Theme.side && Theme.sideK > 0.5 && Theme.sideClockH > 0
    readonly property real stretchPx: onBar ? 0 : Math.max(0, progress - 1) * 220
    property alias hit: hit
    onAllowedChanged: if (!allowed) close()

    // the bar is another window: its pill goes only once this one is over it, and
    // is back before this one leaves, so it never blinks
    Binding { target: Theme; property: "clockOpen"; value: root.p > 0.04 }
    Binding { target: Theme; property: "clockBeside"; value: root.shown && root.onBar }

    function open()   { opening(); wantOpen = true; mass.wake() }
    function close()  { wantOpen = false; if (progress > 0) mass.wake() }
    function toggle() { wantOpen ? close() : open() }
    function holds(item, pos) { return card.contains(item.mapToItem(card, pos)) }

    // ── The finger ──────────────────────────────────────────────────────
    readonly property real openDistance: onBar ? width - 16 - Theme.sideW : Math.max(120, openHeight - Theme.islandDot)
    property real _from: 0
    property real _lastDy: 0
    function soft(x, w) { return x <= -w ? 0 : x >= w ? x : (x + w) * (x + w) / (4 * w) }     // max(0, x), round at the corner
    function dragStart() {
        if (!wantOpen) opening()
        _from = Math.min(1, progress) * openDistance; _lastDy = 0
        dragging = true
        mass.wake()
    }
    function along(t) { return onBar ? t.x : t.y }      // the way it opens
    function dragMove(dy) {
        _lastDy = dy
        const raw = soft(_from + dy - 6, 12) / openDistance
        progress = raw <= 1 ? raw : 1 + 0.25 * (1 - 1 / (1 + 2.5 * (raw - 1)))      // rubber band past open
    }
    function dragEnd() {
        if (!dragging) return
        dragging = false
        if (progress >= 1 || (_lastDy > 0 ? progress > 0.15 : progress >= 0.75)) wantOpen = true
        else wantOpen = false
        mass.wake()
    }

    // ── Where the edges go: from the pill to the card ───────────────────
    readonly property real openHeight: page.implicitHeight + 36
    function mix(a, b) { return a + (b - a) * p }
    readonly property real pillY: Theme.barTop + (Theme.barHeight - Theme.barTop - Theme.islandDot) / 2
    // level with the clock, as far as it fits; over the keyboard while the form is used
    readonly property real openTop: !onBar ? 8 : Math.max(Theme.barHeight + 8,
        Math.min(height - Theme.navHeight - 10 - (Events.editing && Status.keyboardShown ? 370 : 0) - openHeight,
                 Theme.sideClockY + (Theme.sideClockH - openHeight) / 2))
    onOpenTopChanged: if (shown) mass.wake()
    readonly property real gL: mix(onBar ? Theme.sideW : Theme.clockX, 8 + Theme.sideW) - stretchPx * 0.03
    readonly property real gR: mix(onBar ? Theme.sideW : Theme.clockX + Theme.clockW, width - 8) + stretchPx * 0.03
    readonly property real gT: mix(onBar ? Theme.sideClockY : pillY, openTop)
    readonly property real gB: gT + mix(onBar ? Theme.sideClockH : Theme.islandDot, openHeight) + stretchPx
    property real eL: 0; property real eR: 0; property real eT: 0; property real eB: 0    // as drawn
    onOpenHeightChanged: if (shown) mass.wake()

    FrameAnimation {
        id: mass
        property var v: ({ progress: 0, eL: 0, eR: 0, eT: 0, eB: 0 })
        property real lastP: 0
        function wake() {
            if (running) return
            // at rest it is the pill, wherever that is now
            if (root.progress <= 0.001) { root.eL = root.gL; root.eR = root.gR; root.eT = root.gT; root.eB = root.gB }
            lastP = root.progress
            start()
        }
        // one step of a spring: w its speed, z its damping (1: no bounce)
        function pull(o, k, to, w, z, dt) {
            v[k] += (w * w * (to - o[k]) - 2 * z * w * v[k]) * dt
            o[k] += v[k] * dt
        }
        function near(k, to, d) { return Math.abs(root[k] - to) < d && Math.abs(v[k]) < d * 20 }
        onTriggered: {
            const time = Math.min(0.04, Math.max(0.001, frameTime))
            const n = Math.ceil(time / 0.004), dt = time / n
            const o = { progress: root.progress }, open = root.wantOpen
            if (root.dragging)      // the finger moves it: keep its speed for the release
                v.progress += (Math.max(-9, Math.min(9, (o.progress - lastP) / time)) - v.progress) * 0.35
            else for (let i = 0; i < n; i++) {
                pull(o, "progress", open ? 1 : 0, open ? 17 : 16, open ? 0.74 : 1, dt)
                if (o.progress < 0) { o.progress = 0; v.progress = 0 }
            }
            root.progress = o.progress
            lastP = root.progress
            const e = { eL: root.eL, eR: root.eR, eT: root.eT, eB: root.eB }
            for (let i = 0; i < n; i++) {
                const thin = root.onBar ? 0 : Math.max(-8, Math.min(14, v.eB * 0.007))
                pull(e, "eL", root.gL + thin, 30, 0.72, dt)
                pull(e, "eR", root.gR - thin, 34, 0.68, dt)
                pull(e, "eT", root.gT, 40, 0.9, dt)
                pull(e, "eB", root.gB, 46, 0.8, dt)
            }
            root.eL = e.eL; root.eR = e.eR; root.eT = e.eT; root.eB = e.eB
            if (!root.dragging && near("progress", open ? 1 : 0, 0.001) && near("eL", root.gL, 0.2)
                && near("eR", root.gR, 0.2) && near("eT", root.gT, 0.2) && near("eB", root.gB, 0.2)) {
                root.progress = open ? 1 : 0
                root.eL = root.gL; root.eR = root.gR; root.eT = root.gT; root.eB = root.gB
                v = { progress: 0, eL: 0, eR: 0, eT: 0, eB: 0 }
                stop()
            }
        }
    }

    // Closed, the finger goes to this one, a bit bigger than the pill. Once it
    // drags the card is open, but the drag must stay here.
    Item {
        id: hit
        x: 0; y: 0
        width: root.allowed && !Theme.side ? Theme.clockX + Theme.clockW + 8 : 0
        height: root.allowed ? root.pillY + Theme.islandDot + 8 : 0
        TapHandler { enabled: root.allowed && !root.shown; onTapped: if (Date.now() - grip.ended > 150) root.open() }
        DragHandler {
            id: grip
            property double ended: 0
            enabled: root.allowed && !root.wantOpen || active
            target: null
            dragThreshold: 6
            grabPermissions: PointerHandler.CanTakeOverFromAnything
            onActiveChanged: if (active) root.dragStart(); else { ended = Date.now(); root.dragEnd() }
            onActiveTranslationChanged: if (active) root.dragMove(activeTranslation.y)
        }
    }

    HardShadow { parent: root; visible: Theme.hard && card.visible; x: card.x + 5; y: card.y + 5; width: card.width; height: card.height; z: 0 }
    Rectangle {
        id: card
        visible: !root.resting
        x: root.eL
        y: root.eT
        width: Math.max(root.onBar ? 0 : 20, root.eR - root.eL)
        height: Math.max(20, root.eB - root.eT)
        radius: Theme.r(root.mix(Theme.islandDot / 2, 40))
        readonly property real dark: Theme.side || Theme.name === "negro" ? 1 : Math.max(0, 1 - 2 * root.p)      // the pill's colour; tarjeta: black as it opens
        color: Theme.neo ? Theme.qsPanel : Qt.rgba(Theme.barPill.r * dark, Theme.barPill.g * dark, Theme.barPill.b * dark, 1)
        border { width: Theme.name === "negro" ? 1 : Theme.hue(1, Theme.line(0)); color: Theme.name === "negro" ? Theme.hair : Theme.hue(Qt.rgba(1, 1, 1, 0.3 * root.p), Theme.ink) }
        clip: true

        DragHandler {
            enabled: root.wantOpen && !grip.active
            grabPermissions: PointerHandler.CanTakeOverFromItems | PointerHandler.CanTakeOverFromHandlersOfDifferentType
                             | PointerHandler.ApprovesTakeOverByAnything
            target: null
            xAxis.enabled: root.onBar
            yAxis.enabled: !root.onBar
            dragThreshold: 6
            onActiveChanged: active ? root.dragStart() : root.dragEnd()
            onActiveTranslationChanged: if (active) root.dragMove(root.along(activeTranslation))
        }

        ClockRow {
            x: Theme.barPillPad
            height: Theme.islandDot
            opacity: Math.max(0, 1 - root.p * 4)
            visible: opacity > 0 && !root.onBar
        }
        DatePage {
            id: page
            readonly property real full: root.width - 16 - Theme.sideW
            viewWidth: full - 36        // fixed: no reflow while it grows
            x: (card.width - width) / 2
            y: 18 + root.stretchPx / 2
            scale: Math.min(1, card.width / full)
            transformOrigin: Item.Top
            opacity: Math.max(0, Math.min(1, (root.p - 0.2) / 0.6))
            visible: opacity > 0
        }
    }
    Corners {       // "negro": they close on the card as it finishes opening
        x: card.x; y: card.y; width: card.width; height: card.height
        radius: card.radius
        readonly property real near: Math.max(0, Math.min(1, (root.p - 0.6) / 0.4))
        gap: 3 + 13 * (1 - near)
        opacity: near
        visible: opacity > 0
    }
}
