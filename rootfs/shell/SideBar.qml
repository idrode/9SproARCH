// "noctara": its bar, after github.com/deadduck-09/Noctara-Dots, on the left.
// Folded away
// until the arrow at the top left (StatusBar.qml) is tapped; it slides in and
// the windows make room for it. In order: the apps, each workspace with the
// icons of its apps, the line that pulls the island's card out (notices,
// system, GitHub, wallpapers), the clock (tap: calendar), and then the song,
// the notices, the network and battery, the settings and the power menu, each with
// its own panel and nothing else (QuickPanelCard.qml, openAlone). Folded, the
// line is at the top of the screen (Island.qml).
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import QtQuick

PanelWindow {
    id: bar
    required property var island
    required property var panel     // quick settings
    required property var drawer    // app drawer
    required property var gestures  // the overview
    readonly property int thick: Theme.sideWidth
    property var lastCell: null     // whose panel is open: lit

    anchors { left: true; top: true; bottom: true }
    implicitWidth: thick + 6       // and its shadow
    margins.top: Theme.barHeight       // under the arrow
    mask: Region { item: body }
    exclusiveZone: Math.round(thick * Theme.sideK)
    // Hyprland gives the windows the new width but leaves the tape where it was (each
    // window before the active one puts it 46 px further off): focused again, the
    // active one goes to its place, as the bar moves and once it has stopped.
    // A workspace folded or unfolded while out of sight does it when it is shown.
    property var placed: ({})       // the room each workspace was last set for
    function place() {
        const ws = Hyprland.focusedWorkspace, t = Hyprland.activeToplevel
        if (!ws || !t || !t.workspace || t.workspace.id !== ws.id || t.lastIpcObject && t.lastIpcObject.floating) return
        placed[ws.id] = exclusiveZone
        Hyprland.dispatch('hl.dsp.focus({ window = "address:0x' + t.address.replace(/^0x/, "") + '" })')
    }
    onExclusiveZoneChanged: { if (!placing.running) placing.start(); placeLast.restart() }
    Timer { id: placing; interval: 32; onTriggered: bar.place() }
    Timer { id: placeLast; interval: 90; onTriggered: bar.place() }
    Connections {
        target: Hyprland
        function onActiveToplevelChanged() {
            const ws = Hyprland.focusedWorkspace
            if (ws && bar.placed[ws.id] !== bar.exclusiveZone) placeLast.restart()
        }
    }
    // down to the bottom bar, also with the dock pinned (NavBar.qml reserves its room)
    margins.bottom: -Theme.dockRoom
    visible: Theme.sideK > 0
    color: "transparent"
    WlrLayershell.namespace: "nx769j-sidebar"
    TouchLog { name: "nx769j-sidebar" }   // press log (TouchLog.qml)

    // something of the bar to tap: as wide as it, `size` along it
    component Cell: Item {
        id: cell
        signal tapped()
        property bool alone: false      // it opens a panel of its own (openAlone), which takes care of the others
        property int size: 42
        default property alias content: box.data
        width: bar.thick; height: size
        Rectangle { anchors { fill: parent; margins: 3 } color: Theme.sPrimary; opacity: tap.pressed || bar.lastCell === cell && bar.panel.solo !== "" && bar.panel.soloOpen ? 0.45 : 0
                    Behavior on opacity { NumberAnimation { duration: 120 } } }
        Item { id: box; anchors.fill: parent }
        TapHandler { id: tap; onTapped: { if (!cell.alone && bar.panel.expanded) bar.panel.close(); cell.tapped() } }
        // its panel and nothing else, beside the bar (QuickPanelCard.qml)
        function show(what, page) {
            bar.lastCell = cell
            const p = cell.mapToItem(null, 0, 0)
            bar.panel.openAlone(what, Qt.rect(p.x, p.y + Theme.barHeight, cell.width, cell.height), page)
        }
    }
    component Glyph: Icon { anchors.centerIn: parent; filled: false; font.pixelSize: 23; color: Theme.sText }

    function iconOf(t) {
        DesktopEntries.applications.values.length       // asks again once they are read
        const app = t.wayland ? t.wayland.appId || "" : ""
        const e = app !== "" ? DesktopEntries.heuristicLookup(app) : null
        return e && e.icon ? e.icon : "application-x-executable"
    }

    Rectangle {
        id: body
        width: bar.thick; height: parent.height
        HardShadow { off: 4; y: 0 }
        x: -width * (1 - Theme.sideK)
        y: 0
        color: Theme.sSurface
        Rectangle {     // its edge
            x: parent.width - 1; y: 0
            width: 1; height: parent.height
            color: Theme.sLine
        }

        Cell { id: head; onTapped: bar.drawer.toggle(); Glyph { text: "apps"; color: Theme.sAccent } }

        // ── The workspaces, each with its apps ──────────────────────────
        // The number goes there (on the one shown, the overview); an icon
        // goes to that window. They scroll when there is no room for all.
        Flickable {
            id: spaces
            readonly property real room: (line.visible ? line.y : clock.visible ? clock.y : foot.y) - head.height
            x: 0; y: head.height
            width: bar.thick
            height: Math.max(0, room)
            contentWidth: list.width; contentHeight: list.height
            flickableDirection: Flickable.VerticalFlick
            boundsBehavior: Flickable.StopAtBounds
            clip: true
            Column {
                id: list
                Repeater {
                    model: Hyprland.workspaces.values.filter(w => w.id > 0).sort((a, b) => a.id - b.id)
                    Rectangle {
                        id: ws
                        required property var modelData
                        readonly property bool here: Hyprland.focusedWorkspace !== null && Hyprland.focusedWorkspace.id === modelData.id
                        width: group.width; height: group.height
                        color: here ? Theme.sCard : "transparent"
                        Column {
                            id: group
                            Cell {
                                size: 32
                                onTapped: ws.here ? bar.gestures.overview() : Hyprland.dispatch("hl.dsp.focus({ workspace = " + ws.modelData.id + " })")
                                BarText {
                                    anchors.centerIn: parent
                                    text: ws.modelData.id
                                    color: ws.here ? Theme.sAccent : Theme.sTextDim
                                    font.weight: ws.here ? Font.Bold : Font.Normal
                                }
                            }
                            Repeater {
                                model: ws.modelData.toplevels
                                Cell {
                                    id: app
                                    required property var modelData
                                    size: 36
                                    onTapped: Hyprland.dispatch('hl.dsp.focus({ window = "address:0x' + modelData.address.replace(/^0x/, "") + '" })')
                                    AppIcon { anchors.centerIn: parent; implicitWidth: 27; icon: bar.iconOf(app.modelData) }
                                    Rectangle {     // the window in use
                                        visible: Hyprland.activeToplevel === app.modelData
                                        x: 0; y: 5
                                        width: 3; height: parent.height - 10
                                        color: Theme.sOrange
                                    }
                                }
                            }
                        }
                        Rectangle {     // between two
                            x: 10; y: parent.height - 1
                            width: parent.width - 20; height: 1
                            color: Theme.sLine
                        }
                    }
                }
            }
        }

        // ── The line: pulled to the right (or tapped), the island's card ─
        Item {
            id: line
            width: bar.thick; height: 76
            y: (clock.visible ? clock.y : foot.y) - height
            Binding { target: Theme; property: "sideLineY"; value: Theme.barHeight + line.y + line.height / 2 - Theme.islandDot / 2 }
            Rectangle {
                anchors.centerIn: parent
                opacity: 1 - Math.min(1, bar.island.pill * 5)       // it has become the capsule
                width: 4; height: pull.active || lineTap.pressed ? 54 : 44
                color: Theme.sAccent
                Behavior on height { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
            }
            TapHandler { id: lineTap; onTapped: { if (bar.panel.expanded) bar.panel.close(); bar.island.open() } }
            DragHandler {
                id: pull
                target: null
                yAxis.enabled: false
                dragThreshold: 6
                onActiveChanged: {
                    if (active && bar.panel.expanded) bar.panel.close()
                    active ? bar.island.dragStart() : bar.island.dragEnd()
                }
                onActiveTranslationChanged: if (active) bar.island.dragMove(activeTranslation.x * 1.6, 0)     // there is less way than downwards
            }
        }

        // ── The clock ───────────────────────────────────────────────────
        Cell {
            id: clock
            anchors.verticalCenter: parent.verticalCenter
            visible: body.height > foot.height + 420      // on its side there is no room
            size: 104
            Binding { target: Theme; property: "sideClockY"; value: Theme.barHeight + clock.y }
            Binding { target: Theme; property: "sideClockH"; value: clock.visible ? clock.height : 0 }
            onTapped: bar.island.openCalendar()
            Column {
                anchors.centerIn: parent
                BarText { anchors.horizontalCenter: parent.horizontalCenter; text: Qt.formatDateTime(Status.now, "HH"); font.pixelSize: 21; font.weight: Font.Bold; color: Theme.sAccent }
                BarText { anchors.horizontalCenter: parent.horizontalCenter; text: Qt.formatDateTime(Status.now, "mm"); font.pixelSize: 21; font.weight: Font.Bold; color: Theme.sText }
                Item { width: 1; height: 7 }
                Rectangle { anchors.horizontalCenter: parent.horizontalCenter; width: 14; height: 2; color: Theme.sOrange }
                Item { width: 1; height: 5 }
                BarText { anchors.horizontalCenter: parent.horizontalCenter; text: Status.now.toLocaleDateString(Qt.locale("es_ES"), "ddd").replace(".", ""); font.pixelSize: 13; color: Theme.sTextDim }
                BarText { anchors.horizontalCenter: parent.horizontalCenter; text: Status.now.getDate(); font.pixelSize: 13; color: Theme.sTextDim }
            }
        }

        // ── The end: what goes on, and the panels ───────────────────────
        Column {
            id: foot
            x: 0
            y: parent.height - height - Theme.navHeight       // clear of the pill's zone
            Cell {                                          // the song playing
                visible: Media.shown
                size: body.height > 800 ? 96 : 42      // on its side there is no room
                onTapped: bar.island.openMini()
                Spectrum { anchors.centerIn: parent; vertical: true; length: parent.height - 12; thick: 32 }
            }
            Cell {
                visible: Recorder.active
                Rectangle { anchors.centerIn: parent; width: 12; height: 12; color: Theme.sError }
            }
            Cell {
                visible: (Tor.on || Tor.connecting)
                alone: true; onTapped: show("settings", "net")
                TorIcon { anchors.centerIn: parent; implicitWidth: 21; implicitHeight: 21; connecting: Tor.connecting; on: Tor.on; color: Theme.sText }
            }
            Cell {
                visible: Status.tailscaleInstalled && (Status.tailscaleUp || Status.tailscaleConnecting)
                alone: true; onTapped: show("tailscale")
                TailscaleIcon { anchors.centerIn: parent; dot: 4.5; gap: 2; color: Theme.sText; connecting: Status.tailscaleConnecting }
            }
            Cell {                                          // the notices: a dot while there are some
                onTapped: bar.island.openNotices()
                Glyph { text: Silence.on ? "notifications_off" : "notifications" }
                Rectangle { visible: Notifs.list.values.length > 0; x: parent.width / 2 + 5; y: 9; width: 8; height: 8; color: Theme.sOrange }
            }
            Cell {
                visible: Status.btOn
                alone: true; onTapped: show("bluetooth")
                Glyph { text: Status.btDevice ? "bluetooth_connected" : "bluetooth" }
            }
            Cell {
                alone: true; onTapped: show("wifi")
                WifiIcon { anchors.centerIn: parent; implicitWidth: 22; implicitHeight: 22; powered: Status.wifiPowered; bars: Status.wifiBars(); color: Theme.sText }
            }
            Cell {
                size: 46
                alone: true; onTapped: show("settings", "net")
                Column {
                    anchors.centerIn: parent
                    opacity: Status.dataSwitch && !Status.dataOn ? 0.4 : 1
                    CellIcon { anchors.horizontalCenter: parent.horizontalCenter; width: 20; height: 20; powered: Status.cellOn; bars: Status.cellBars(); color: Theme.sText }
                    BarText {
                        anchors.horizontalCenter: parent.horizontalCenter
                        visible: text !== ""
                        text: Status.cell ? Status.cell.tech + (Status.cell.roaming ? " R" : "") : ""
                        font.pixelSize: 11; color: Theme.sTextDim
                    }
                }
            }
            Cell {                                          // the battery, standing
                size: 58
                alone: true; onTapped: show("settings", "battery")
                Column {
                    anchors.centerIn: parent
                    spacing: 3
                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 15; height: 26; color: Theme.sLine
                        Rectangle {
                            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                            height: parent.height * Status.batteryPct / 100
                            color: Status.batteryPct <= 15 && !Status.charging ? Theme.sError : Theme.sAccent
                        }
                        Icon { visible: Status.charging; anchors.centerIn: parent; text: "bolt"; font.pixelSize: 16; color: Theme.sSurface }
                    }
                    BarText { anchors.horizontalCenter: parent.horizontalCenter; text: Math.round(Status.batteryPct); font.pixelSize: 12; color: Theme.sTextDim }
                }
            }
            Cell { alone: true; onTapped: show("settings"); Glyph { text: "settings" } }
            Cell { alone: true; onTapped: show("power"); Glyph { text: "power_settings_new"; color: Theme.sError } }
        }
    }
}
