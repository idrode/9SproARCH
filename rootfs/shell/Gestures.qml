// Edge gestures, Android style. One full-screen transparent overlay whose
// input mask is only the edge strips, so the rest of the screen goes to the
// windows; the feedback (pill, back arrow) is drawn anywhere on it.
//
//   bottom edge, short swipe up ...... dock over the apps (Dock floating)
//   bottom edge, long swipe up ....... workspace overview (ScrollOverview,
//                                      the laptop's plugin; touch inside it:
//                                      drag scrolls, tap opens, hold+drag moves)
//   bottom-left corner, swipe up ..... new workspace (first empty one)
//   bottom-right corner, swipe up .... show / hide the keyboard
//   left or right edge, swipe in ..... back: closes the island / recents /
//                                      keyboard, else sends XF86Back
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import QtQuick

PanelWindow {
    id: root

    required property var island
    required property var panel     // quick settings
    required property var drawer    // app drawer
    required property var recents
    required property var dock      // the floating one
    readonly property bool suspended: island.expanded || panel.expanded || drawer.expanded

    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "nx769j-gestures"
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
        Hyprland.dispatch('hl.dsp.focus({ workspace = "empty" })')
    }
    function back() {
        if (island.expanded) { island.close(); return }
        if (panel.expanded)  { panel.close(); return }
        if (drawer.expanded) { drawer.close(); return }
        if (recents.shown)   { recents.close(); return }
        if (Status.keyboardShown) { Status.setKeyboard(false); return }
        Hyprland.dispatch('hl.dsp.send_shortcut({ mods = "", key = "XF86Back" })')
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
        dock.show()
    }
    function overview() {
        dock.hide()
        island.close()
        panel.close()
        recents.close()
        if (Status.keyboardShown) Status.setKeyboard(false)
        Hyprland.dispatch('hl.plugin.scrolloverview.overview("toggle all")')
    }

    // ── Bottom edge ─────────────────────────────────────────────────────
    readonly property int homeDistance: 40      // px up to count as a swipe
    readonly property int overviewDistance: 160 // longer: overview; shorter: dock
    readonly property real cornerShare: 0.18    // left part = new workspace, right part = keyboard

    Item {
        id: bottomZone
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        height: root.suspended ? 0 : Theme.navHeight

        property int corner: 0      // -1 left (new workspace), 1 right (keyboard), 0 middle
        property real travel: 0     // px moved up (kept after release)

        DragHandler {
            id: up
            target: null
            xAxis.enabled: false
            dragThreshold: 6
            onActiveChanged: {
                if (active) {
                    const x = centroid.pressPosition.x
                    bottomZone.corner = x < bottomZone.width * root.cornerShare ? -1
                                      : x > bottomZone.width * (1 - root.cornerShare) ? 1 : 0
                    bottomZone.travel = 0
                    return
                }
                const dy = bottomZone.travel
                if (bottomZone.corner === 1) {
                    if (dy > root.homeDistance / 2) Status.setKeyboard(!Status.keyboardShown)
                } else if (dy > root.homeDistance) {
                    if (bottomZone.corner === -1) root.home()
                    else if (dy > root.overviewDistance) root.overview()
                    else root.showDock()
                }
            }
            // (Qt 6.12: "translation" stays 0, activeTranslation is the live one)
            onActiveTranslationChanged: if (active) bottomZone.travel = -activeTranslation.y
        }
    }

    // The pill: follows the finger up a little, as feedback.
    Rectangle {
        readonly property real lift: up.active ? Math.min(60, bottomZone.travel / 3) : 0
        // wider once the swipe is long enough for the overview
        width: bottomZone.corner !== 0 && up.active ? 40
               : up.active && bottomZone.travel > root.overviewDistance ? 170 : 110
        height: 4
        radius: 2
        color: "#d0d0d0"
        opacity: root.suspended || Theme.appFullscreen ? 0 : 0.9
        x: !up.active || bottomZone.corner === 0 ? (parent.width - width) / 2
           : bottomZone.corner === 1 ? parent.width - width - 18 : 18
        y: parent.height - Theme.navHeight / 2 - height / 2 - Math.max(0, lift)
        Behavior on y { enabled: !up.active; NumberAnimation { duration: Theme.animNormal; easing.type: Easing.OutCubic } }
        Behavior on width { NumberAnimation { duration: Theme.animFast } }
        Behavior on x { NumberAnimation { duration: Theme.animFast } }
    }

    // ── Side edges: back ────────────────────────────────────────────────
    readonly property int backDistance: 60

    component BackEdge: Item {
        id: edge
        property bool fromLeft: true
        readonly property real pull: drag.active ? Math.max(0, fromLeft ? drag.activeTranslation.x : -drag.activeTranslation.x) : 0
        readonly property real pressY: drag.centroid.pressPosition.y + y
        width: root.suspended ? 0 : Theme.edgeWidth
        anchors { top: parent.top; bottom: parent.bottom
                  topMargin: Theme.barHeight; bottomMargin: Theme.navHeight }
        DragHandler {
            id: drag
            target: null
            yAxis.enabled: false
            dragThreshold: 6
            onActiveChanged: {
                if (active) edge.lastPull = 0
                else if (edge.lastPull > root.backDistance) root.back()
            }
            onActiveTranslationChanged: if (active) edge.lastPull = edge.pull
        }
        property real lastPull: 0
    }

    BackEdge { id: leftZone;  anchors.left: parent.left;   fromLeft: true }
    BackEdge { id: rightZone; anchors.right: parent.right; fromLeft: false }

    // The back arrow: a bubble that grows out of the edge.
    Repeater {
        model: [leftZone, rightZone]
        Rectangle {
            required property var modelData
            readonly property var edge: modelData
            readonly property real grow: Math.min(1, edge.pull / root.backDistance)
            visible: edge.pull > 2
            width: 44; height: 44; radius: 22
            color: grow >= 1 ? "#e8e8e8" : "#3a3a3e"
            x: edge.fromLeft ? -width + grow * (width + 10) : root.width - grow * (width + 10)
            y: edge.pressY - height / 2
            Icon {
                anchors.centerIn: parent
                text: "arrow_back"
                color: parent.grow >= 1 ? "#000000" : "#ffffff"
            }
        }
    }
}
