// The island: a black capsule over the centre of the status bar, wide like
// the iPhone's Dynamic Island. It is meant to become a control centre for
// the open apps; for now it opens into a black card with the system view of
// the laptop's island (SysHtopView: CPU / memory graphs and an htop-like
// header). More panels go into the card's column; `mode` picks the one
// shown: "sys" (the default) or "wallpaper" (WallpaperPicker.qml, opened
// from the quick settings or `qs ipc call island wallpapers`). Back to
// "sys" once closed.
//
// It follows the finger, like the quick settings: `progress` goes 0
// (closed) .. 1 (open) and drives its size, place, corners and fades.
// Pulled past open it stretches downwards like a rubber band; let go, it
// springs to open (with a little bounce) or eases closed, depending on the
// direction you were pulling. Open, a drag up anywhere (card or screen)
// closes it the same way. A tap opens it, a tap outside closes it.
// (Quick settings live in QuickPanel.qml, pulled from the bar's right part.)
//
// One full-screen transparent layer holds both states, so the morph is just
// a Rectangle changing size (each frame on the GPU), not a Wayland surface
// being resized. The input mask (Region) is the capsule while closed, so
// touches anywhere else go to the windows below; open, it is the whole
// screen, so a tap or a drag outside the card reaches it too.
import Quickshell
import Quickshell.Wayland
import QtQuick
import QtQuick.Layouts

PanelWindow {
    id: root

    // ── State: 0 closed .. 1 open, past 1 stretched ─────────────────────
    property real progress: 0
    property bool dragging: false
    readonly property bool expanded: progress > 0.001 || dragging
    readonly property real p: Math.max(0, Math.min(1, progress))   // the morph, 0..1
    readonly property real stretchPx: Math.max(0, progress - 1) * 220

    // open: a spring (overshoots into the stretch: the bounce);
    // closed: eased, so the capsule never goes below its size
    SpringAnimation { id: springOpen; target: root; property: "progress"; to: 1
                      spring: 3.2; damping: 0.3; mass: 1; epsilon: 0.002 }
    NumberAnimation { id: easeClose; target: root; property: "progress"; to: 0
                      duration: Theme.animShrink; easing.type: Easing.OutCubic }
    property string mode: "sys"
    onExpandedChanged: if (!expanded) mode = "sys"
    function open()   { easeClose.stop(); springOpen.restart() }
    function openWallpapers() { mode = "wallpaper"; open() }
    function close()  { springOpen.stop(); easeClose.restart() }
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
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    mask: Region { item: root.expanded ? scrim : capsule }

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
            enabled: root.expanded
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
    readonly property int compactWidth: Math.max(Theme.islandWidth, compact.implicitWidth + 32)
    readonly property real compactY: Theme.barTop + (Theme.barHeight - Theme.barTop - compactHeight) / 2
    readonly property real openHeight: card.implicitHeight + 36
    function mix(a, b) { return a + (b - a) * root.p }

    Rectangle {
        id: capsule
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.horizontalCenterOffset: root.mix(root.compactShift, 0)
        y: root.mix(root.compactY, 8)
        // stretched: longer, and a touch wider, like a membrane pulled down
        width:  root.mix(root.compactWidth, root.cardWidth) + root.stretchPx * 0.06
        height: root.mix(root.compactHeight, root.openHeight) + root.stretchPx
        radius: root.mix(root.compactHeight / 2, 40)
        color: "#000000"            // black, no border (iPhone)
        visible: opacity > 0        // also with an app fullscreen (user request)
        opacity: root.expanded ? 1 : Status.barOpacity   // quick settings coming down
        clip: true

        TapHandler { enabled: !root.expanded; onTapped: root.open() }
        DragHandler {
            target: null
            xAxis.enabled: false
            dragThreshold: 6
            onActiveChanged: active ? root.dragStart() : root.dragEnd()
            onActiveTranslationChanged: if (active) root.dragMove(activeTranslation.y)
        }

        // ── Closed: what is going on, in one line ───────────────────────
        Row {
            id: compact
            anchors.centerIn: parent
            spacing: 8
            opacity: Math.max(0, 1 - root.p * 3)     // gone in the first third
            visible: opacity > 0

            Icon {
                text: Status.charging ? "bolt" : (Status.btDevice ? "headphones" : "calendar_today")
                font.pixelSize: 21
                color: Status.charging ? Theme.ok : Theme.fg
                anchors.verticalCenter: parent.verticalCenter
            }
            Label {
                anchors.verticalCenter: parent.verticalCenter
                font.pixelSize: 16
                text: Status.charging ? Status.batteryPct + "%"
                    : Status.btDevice ? Status.btDevice.name
                    : Status.now.toLocaleDateString(Qt.locale("es_ES"), "ddd d MMM")
            }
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

            // The laptop island's system pill (graphs + htop-like header)
            SysHtopView {
                visible: root.mode === "sys"
                sysState: sysInfo
                viewWidth: card.width
                viewHeight: 112
            }

            // Wallpapers (~/Pictures/wallpapers)
            WallpaperPicker {
                visible: root.mode === "wallpaper"
                active: visible && root.expanded
                viewWidth: card.width
                Layout.preferredWidth: card.width
                Layout.preferredHeight: implicitHeight
            }
        }
    }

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
        active: root.expanded && root.mode === "sys"
    }
}
