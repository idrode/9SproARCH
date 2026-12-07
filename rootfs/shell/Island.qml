// The island: a black capsule over the centre of the status bar, wide like
// the iPhone's Dynamic Island. It is meant to become a control centre for
// the open apps; for now, tap it (or pull it down) and it grows into a
// black card with the system view of the laptop's island (SysHtopView:
// CPU / memory graphs and an htop-like header). Tap outside or swipe it up
// to close.
// (Quick settings live in QuickPanel.qml, pulled from the bar's right part.)
//
// One full-screen transparent layer holds both states, so the morph is just
// a Rectangle changing size (each frame on the GPU), not a Wayland surface
// being resized. The input mask (Region) is the capsule while closed, so
// touches anywhere else go to the windows below; open, it is the whole
// screen, so a tap outside the card closes it.
import Quickshell
import Quickshell.Wayland
import QtQuick
import QtQuick.Layouts

PanelWindow {
    id: root

    property bool expanded: false
    function open()  { expanded = true }
    function close() { expanded = false }
    function toggle() { expanded ? close() : open() }

    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay       // over the on-screen keyboard
    WlrLayershell.namespace: "nx769j-island"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    mask: Region { item: root.expanded ? scrim : Theme.appFullscreen ? pullStrip : capsule }

    // Dims the screen behind the open card; a tap here closes it.
    Rectangle {
        id: scrim
        anchors.fill: parent
        color: "#000000"
        opacity: root.expanded ? 0.45 : 0
        Behavior on opacity { NumberAnimation { duration: Theme.animNormal; easing.type: Easing.OutCubic } }
        // Pointer handlers under the card get its taps too: close only
        // when the tap is outside the card.
        TapHandler {
            enabled: root.expanded
            onTapped: eventPoint => {
                const p = scrim.mapToItem(capsule, eventPoint.position)
                if (!capsule.contains(p)) root.close()
            }
        }
    }

    // ── The capsule ─────────────────────────────────────────────────────

    readonly property int cardWidth: width - 16
    // closed: size and place in Theme (islandWidth / Height / Shift)
    readonly property int compactHeight: Theme.islandHeight
    readonly property int compactShift: Theme.islandShift
    readonly property int compactWidth: Theme.islandWidth

    // App fullscreen: the capsule hides; a pull down from the top centre
    // (between the clock and the quick settings zone) opens the card.
    Item {
        id: pullStrip
        anchors { top: parent.top; horizontalCenter: parent.horizontalCenter }
        width: parent.width * 0.3
        height: Theme.barHeight + 6
        DragHandler {
            enabled: Theme.appFullscreen && !root.expanded
            target: null
            xAxis.enabled: false
            dragThreshold: 4
            onActiveTranslationChanged: if (active && activeTranslation.y > 24) root.open()
        }
    }

    Rectangle {
        id: capsule
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.horizontalCenterOffset: root.expanded ? 0 : root.compactShift
        Behavior on anchors.horizontalCenterOffset { NumberAnimation { duration: Theme.animNormal; easing.type: Easing.OutCubic } }
        y: root.expanded ? 8 : Theme.barTop + (Theme.barHeight - Theme.barTop - root.compactHeight) / 2
        width:  root.expanded ? root.cardWidth : Math.max(root.compactWidth, compact.implicitWidth + 32)
        height: root.expanded ? card.implicitHeight + 36 : root.compactHeight
        radius: root.expanded ? 40 : height / 2
        color: "#000000"            // black, no border (iPhone)
        visible: (root.expanded || !Theme.appFullscreen) && opacity > 0
        opacity: root.expanded ? 1 : Status.barOpacity   // quick settings coming down
        clip: true

        // Grow with a small overshoot (spring-like), shrink without.
        Behavior on width  { NumberAnimation { duration: root.expanded ? Theme.animMorph : Theme.animShrink
                                               easing.type: root.expanded ? Easing.OutBack : Easing.OutCubic
                                               easing.overshoot: 0.8 } }
        Behavior on height { NumberAnimation { duration: root.expanded ? Theme.animMorph : Theme.animShrink
                                               easing.type: root.expanded ? Easing.OutBack : Easing.OutCubic
                                               easing.overshoot: 0.8 } }
        Behavior on radius { NumberAnimation { duration: Theme.animNormal; easing.type: Easing.OutCubic } }
        Behavior on y      { NumberAnimation { duration: Theme.animNormal; easing.type: Easing.OutCubic } }

        // Closed: tap opens; a pull down opens too.
        TapHandler { enabled: !root.expanded; onTapped: root.open() }
        DragHandler {
            id: pull
            target: null
            yAxis.enabled: true; xAxis.enabled: false
            onActiveTranslationChanged: {
                if (!active) return
                if (!root.expanded && activeTranslation.y > 24) root.open()
                else if (root.expanded && activeTranslation.y < -40) root.close()
            }
        }

        // ── Closed: what is going on, in one line ───────────────────────
        Row {
            id: compact
            anchors.centerIn: parent
            spacing: 8
            opacity: root.expanded ? 0 : 1
            visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: Theme.animFast } }

            Icon {
                text: Status.charging ? "bolt" : (Status.btDevice ? "headphones" : "calendar_today")
                font.pixelSize: 24
                color: Status.charging ? Theme.ok : Theme.fg
                anchors.verticalCenter: parent.verticalCenter
            }
            Label {
                anchors.verticalCenter: parent.verticalCenter
                font.pixelSize: 18
                text: Status.charging ? Status.batteryPct + "%"
                    : Status.btDevice ? Status.btDevice.name
                    : Status.now.toLocaleDateString(Qt.locale("es_ES"), "ddd d MMM")
            }
        }

        // ── Open: the card ──────────────────────────────────────────────
        ColumnLayout {
            id: card
            x: 18; y: 18
            width: root.cardWidth - 36      // fixed: no reflow while it grows
            spacing: 14
            opacity: root.expanded ? 1 : 0
            visible: opacity > 0
            Behavior on opacity {
                SequentialAnimation {
                    PauseAnimation { duration: root.expanded ? 110 : 0 }
                    NumberAnimation { duration: root.expanded ? 200 : 100; easing.type: Easing.OutCubic }
                }
            }

            // The laptop island's system pill (graphs + htop-like header)
            SysHtopView {
                sysState: sysInfo
                viewWidth: card.width
                viewHeight: 112
            }
        }
    }

    // ── System state, polled only while the card is open ────────────────
    SysInfo {
        id: sysInfo
        active: root.expanded
    }
}
