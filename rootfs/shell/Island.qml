// The island: a capsule over the centre of the status bar, for the phone
// talking to you (iPhone-like): for now, tap it (or pull it down) and it
// grows into a card with the system usage: CPU, memory, temperatures,
// battery draw. Later: notifications. Tap outside or swipe it up to close.
// (Quick settings live in QuickPanel.qml, pulled from the bar's right part.)
//
// One full-screen transparent layer holds both states, so the morph is just
// a Rectangle changing size (each frame on the GPU), not a Wayland surface
// being resized. The input mask (Region) is the capsule while closed, so
// touches anywhere else go to the windows below; open, it is the whole
// screen, so a tap outside the card closes it.
import Quickshell
import Quickshell.Io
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
    readonly property int compactHeight: Theme.barHeight - Theme.barTop - 6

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
        y: root.expanded ? 8 : 3 + Theme.barTop
        width:  root.expanded ? root.cardWidth : Math.max(92, compact.implicitWidth + 24)
        height: root.expanded ? card.implicitHeight + 32 : root.compactHeight
        radius: root.expanded ? 32 : height / 2
        color: Theme.island
        visible: (root.expanded || !Theme.appFullscreen) && opacity > 0
        opacity: root.expanded ? 1 : Status.barOpacity   // quick settings coming down
        border.color: Theme.islandEdge
        border.width: 1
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
            spacing: 5
            opacity: root.expanded ? 0 : 1
            visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: Theme.animFast } }

            Icon {
                text: Status.charging ? "bolt" : (Status.btDevice ? "headphones" : "calendar_today")
                font.pixelSize: 14
                color: Status.charging ? Theme.ok : Theme.fg
                anchors.verticalCenter: parent.verticalCenter
            }
            Label {
                anchors.verticalCenter: parent.verticalCenter
                font.pixelSize: 12
                text: Status.charging ? Status.batteryPct + "%"
                    : Status.btDevice ? Status.btDevice.name
                    : Status.now.toLocaleDateString(Qt.locale("es_ES"), "ddd d MMM")
            }
        }

        // ── Open: the card ──────────────────────────────────────────────
        ColumnLayout {
            id: card
            x: 16; y: 16
            width: root.cardWidth - 32      // fixed: no reflow while it grows
            spacing: 14
            opacity: root.expanded ? 1 : 0
            visible: opacity > 0
            Behavior on opacity {
                SequentialAnimation {
                    PauseAnimation { duration: root.expanded ? 110 : 0 }
                    NumberAnimation { duration: root.expanded ? 200 : 100; easing.type: Easing.OutCubic }
                }
            }

            // Header: what this is, how long the phone has been up.
            RowLayout {
                Layout.fillWidth: true
                Icon { text: "monitoring"; font.pixelSize: 20 }
                Label { text: "Sistema"; font.pixelSize: 16; font.weight: Font.Medium }
                Item { Layout.fillWidth: true }
                Label {
                    text: root.sys ? "encendido " + root.uptimeText(root.sys.uptime) : ""
                    font.pixelSize: 12
                    color: Theme.fgDim
                }
            }

            Meter {
                icon: "memory"
                title: "CPU"
                value: root.cpu
                detail: root.cpu < 0 ? "…" : Math.round(root.cpu * 100) + " % · "
                        + (root.sys ? (root.sys.freq / 1e6).toFixed(1) + " GHz" : "")
            }
            Meter {
                icon: "memory_alt"
                title: "Memoria"
                value: root.sys ? 1 - root.sys.memAvail / root.sys.memTotal : 0
                detail: root.sys ? ((root.sys.memTotal - root.sys.memAvail) / 1048576).toFixed(1)
                        + " / " + (root.sys.memTotal / 1048576).toFixed(1) + " GB" : "…"
            }
            Meter {
                icon: Status.charging ? "battery_charging_full" : "battery_full"
                title: "Batería"
                value: Status.batteryPct / 100
                good: true
                detail: Status.batteryPct + " %" + (root.watts > 0.05 ? " · " + root.watts.toFixed(1) + " W" : "")
                        + (root.sys ? " · " + ({ "Charging": "cargando", "Discharging": "gastando",
                                                  "Full": "llena", "Not charging": "en pausa" }[root.sys.status] || "") : "")
            }

            // Temperatures and load, in one row of small cards.
            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                Repeater {
                    model: [
                        { label: "CPU",     value: root.sys ? Math.round(root.sys.cpuTemp / 1000) + "°" : "–" },
                        { label: "GPU",     value: root.sys ? Math.round(root.sys.gpuTemp / 1000) + "°" : "–" },
                        { label: "Batería", value: root.sys ? Math.round(root.sys.batTemp / 1000) + "°" : "–" },
                        { label: "Carga",   value: root.sys ? root.sys.load : "–" },
                    ]
                    delegate: Rectangle {
                        required property var modelData
                        Layout.fillWidth: true
                        implicitHeight: 58
                        radius: 18
                        color: Theme.tile
                        Column {
                            anchors.centerIn: parent
                            spacing: 1
                            Label { anchors.horizontalCenter: parent.horizontalCenter
                                    text: modelData.value; font.pixelSize: 18 }
                            Label { anchors.horizontalCenter: parent.horizontalCenter
                                    text: modelData.label; font.pixelSize: 11; color: Theme.fgDim }
                        }
                    }
                }
            }
        }
    }

    // ── System usage (nx769j-sysmon), sampled only while the card is open ──
    property var sys: null
    property real cpu: -1           // 0..1, -1 until two samples
    property var _prev: null
    readonly property real watts: sys ? Math.abs(sys.cur) * sys.volt / 1e12 : 0
    function uptimeText(s) {
        const h = Math.floor(s / 3600), m = Math.floor(s % 3600 / 60)
        return h > 0 ? h + " h " + m + " min" : m + " min"
    }
    Process {
        running: root.expanded
        command: ["nx769j-sysmon"]
        onRunningChanged: if (!running) { root._prev = null; root.cpu = -1 }
        stdout: SplitParser {
            onRead: line => {
                let d
                try { d = JSON.parse(line) } catch (e) { return }
                if (root._prev && d.total > root._prev.total)
                    root.cpu = (d.busy - root._prev.busy) / (d.total - root._prev.total)
                root._prev = d
                root.sys = d
            }
        }
    }
}
