// Quick settings: pull down on the right part of the status bar (right of
// the island) and a card comes down, centred, with your finger, as far as you pull
// (let go past a third: it opens; less: it goes back up), with the clock,
// the toggles (Wi‑Fi,
// Bluetooth, rotation, mobile network, keyboard), brightness, volume and
// the power buttons. Push it up the same way (it follows the finger), tap
// outside or swipe back to close.
//
// Behind it the screen blurs as it comes down: a still capture of the
// screen (taken when the pull starts, before anything of the panel is
// drawn) blurred by the progress. The bar's clock flies into the card's big
// clock, growing, and cross-fades into it.
//
// One full-screen transparent layer: closed, its input mask is only the
// pull zone on the bar, so everything else goes to the windows below.
import Quickshell
import Quickshell.Wayland
import QtQuick
import QtQuick.Effects
import QtQuick.Layouts

PanelWindow {
    id: panel

    // 0 = hidden above the screen, 1 = open; follows the finger while
    // dragging. Past 1 (pulled on further, or the bounce): the card stays
    // and its buttons stretch (stretchPx), then spring back.
    property real progress: 0
    readonly property real stretchPx: Math.max(0, progress - 1) * 200
    property bool dragging: false
    property real _dragFrom: 0
    readonly property bool expanded: progress > 0
    onShownChanged: Status.quickPanel = shown   // the bar and island fade out
    readonly property real travel: sheet.height + 28
    property real _travel: 1    // fixed for the whole drag: the card grows as it stretches
    // opening (and letting go of a stretched card) bounces; closing does not
    // a spring: comes (or goes back) to 1, passing it a little and settling
    SpringAnimation { id: openAnim; target: panel; property: "progress"; to: 1
                      spring: 3.2; damping: 0.32; mass: 1; epsilon: 0.002 }
    NumberAnimation { id: closeAnim; target: panel; property: "progress"; to: 0
                      duration: Theme.animNormal; easing.type: Easing.OutCubic }
    function refresh() { Status.refreshWifi(); Status.refreshBrightness(); Status.refreshRotation() }
    function opening() {
        if (progress !== 0) return
        refresh()
        snapGaveUp = false
        snapWait.restart()
        snapLoader.active = false
        snapLoader.active = true
    }
    // no capture after 200 ms (screencopy failed?): show it anyway, unblurred
    property bool snapGaveUp: false
    Timer { id: snapWait; interval: 200; onTriggered: panel.snapGaveUp = true }
    function open()  { opening(); closeAnim.stop(); openAnim.restart() }
    function close() { openAnim.stop(); closeAnim.restart(); confirmOff = false }
    function toggle() { expanded ? close() : open() }
    function dragStart() {
        openAnim.stop(); closeAnim.stop(); opening()
        _dragFrom = Math.min(progress, 1); _travel = travel - stretchPx; dragging = true
    }
    // nothing of the panel is drawn until the capture of the screen is in
    // (a frame or two), so the capture never contains the panel itself
    readonly property bool snapReady: snapLoader.item ? snapLoader.item.hasContent : false
    readonly property real shown: snapReady || snapGaveUp ? progress : 0
    onProgressChanged: if (progress === 0 && !dragging) snapLoader.active = false
    // past the end the finger meets more and more resistance (rubber band)
    function dragMove(dy) {
        const raw = _dragFrom + dy / _travel
        if (raw <= 1) { progress = Math.max(0, raw); return }
        const over = raw - 1
        progress = 1 + 0.22 * (1 - 1 / (1 + 3 * over))
    }
    // let go: open past a third when pulling down, close past a third when pushing up
    function dragEnd() {
        if (!dragging) return       // once per drag (let go and cancel both end it)
        dragging = false
        if (_dragFrom < 0.5 ? progress > 0.33 : progress > 0.67) open(); else close()   // open() springs back from a stretch
    }

    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay       // over the on-screen keyboard
    WlrLayershell.namespace: "nx769j-quick-settings"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    mask: Region { item: panel.expanded ? scrim : pullZone }

    // Right part of the status bar: pull down here to open.
    Item {
        id: pullZone
        anchors { top: parent.top; right: parent.right }
        width: parent.width * 0.38
        height: Theme.barHeight + 6
        DragHandler {
            target: null
            xAxis.enabled: false
            dragThreshold: 4
            onActiveChanged: active ? panel.dragStart() : panel.dragEnd()
            onCanceled: if (panel.dragging) panel.dragEnd()
            onActiveTranslationChanged: if (active) panel.dragMove(activeTranslation.y)
        }
    }

    // The screen behind, still, blurred more as the panel comes down.
    Loader {
        id: snapLoader
        anchors.fill: parent
        active: false
        sourceComponent: ScreencopyView {
            captureSource: panel.screen
            live: false
            visible: false          // only through the blur below
        }
    }
    MultiEffect {
        anchors.fill: parent
        source: snapLoader.item
        visible: panel.snapReady && panel.shown > 0
        autoPaddingEnabled: false
        blurEnabled: true
        blurMax: 48
        blur: Math.min(1, panel.shown)
    }

    Rectangle {
        id: scrim
        anchors.fill: parent
        color: "#000000"
        opacity: 0.35 * panel.shown
        TapHandler {
            enabled: panel.expanded
            onTapped: eventPoint => {
                const p = scrim.mapToItem(sheet, eventPoint.position)
                if (!sheet.contains(p)) panel.close()
            }
        }
    }

    readonly property int cardWidth: Math.min(width - 16, 420)   // not wall to wall

    // The card: slides down from above the screen.
    Rectangle {
        id: sheet
        // centred at the top (it is still pulled from the bar's right part)
        anchors.horizontalCenter: parent.horizontalCenter
        width: panel.cardWidth
        height: card.implicitHeight + 32
        y: 8 - (1 - Math.min(1, panel.shown)) * panel.travel   // open: 8 px from the top, whatever its height
        radius: 32
        color: "transparent"    // only the pills, over the dimmed screen
        visible: panel.shown > 0
        // fades in over the first 40 % of the way down (and out over the
        // last 40 % going up), so it does not just slide in out of nowhere
        opacity: Math.min(1, panel.shown / 0.4)
        scale: 0.94 + 0.06 * Math.min(1, panel.shown / 0.4)
        transformOrigin: Item.Top

        // open: drag it up (or back down) with the finger
        DragHandler {
            target: null
            xAxis.enabled: false
            onActiveChanged: active ? panel.dragStart() : panel.dragEnd()
            onCanceled: if (panel.dragging) panel.dragEnd()
            onActiveTranslationChanged: if (active) panel.dragMove(activeTranslation.y)
        }

        ColumnLayout {
            id: card
            x: 16; y: 16
            width: panel.cardWidth - 32
            spacing: 14

            // Clock, date and battery.
            RowLayout {
                Layout.fillWidth: true
                ColumnLayout {
                    id: clockCol
                    spacing: -2
                    Label {
                        // its place only: the flying clock (below) is drawn here
                        id: bigClock
                        text: Qt.formatDateTime(Status.now, "HH:mm")
                        font.pixelSize: 44
                        font.weight: Font.Light
                        opacity: 0
                    }
                    Label {
                        text: {
                            const s = Status.now.toLocaleDateString(Qt.locale("es_ES"), "dddd, d 'de' MMMM")
                            return s.charAt(0).toUpperCase() + s.slice(1)
                        }
                        font.pixelSize: 13
                        color: Theme.fgDim
                    }
                }
                Item { Layout.fillWidth: true }
                ColumnLayout {
                    spacing: 4
                    BatteryGlyph { scale_: 1.6; Layout.alignment: Qt.AlignRight }
                    Label {
                        Layout.alignment: Qt.AlignRight
                        text: Status.batteryPct + "%" + (Status.charging ? " · cargando" : "")
                        font.pixelSize: 12
                        color: Theme.fgDim
                    }
                }
            }

            // Quick settings, two columns:
            //   Wi‑Fi     Bluetooth
            //   VPN       mobile network
            //   rotation  QR code
            // (VPN and QR: reserved, not there yet)
            GridLayout {
                Layout.fillWidth: true
                columns: 2
                columnSpacing: 8
                rowSpacing: 8
                uniformCellWidths: true

                Tile {
                    Layout.fillWidth: true
                    stretch: panel.stretchPx / 3
                    icon: Status.wifiIcon()
                    title: "Wi‑Fi"
                    subtitle: !Status.wifiPowered ? "Apagada"
                            : Status.wifi ? Status.wifi.ssid.replace(/\\x20/g, " ").trim()
                            : "Sin conexión"
                    active: Status.wifiPowered
                    onToggled: Status.setWifi(!Status.wifiPowered)
                }
                Tile {
                    Layout.fillWidth: true
                    stretch: panel.stretchPx / 3
                    icon: Status.btDevice ? "bluetooth_connected" : (Status.btOn ? "bluetooth" : "bluetooth_disabled")
                    title: "Bluetooth"
                    subtitle: Status.btDevice ? Status.btDevice.name : (Status.btOn ? "Activado" : "Desactivado")
                    active: Status.btOn
                    onToggled: Status.setBluetooth(!Status.btOn)
                }
                Tile {
                    Layout.fillWidth: true
                    stretch: panel.stretchPx / 3
                    icon: "vpn_lock"
                    title: "VPN"
                    subtitle: "Próximamente"
                    toggleable: false
                }
                Tile {
                    Layout.fillWidth: true
                    stretch: panel.stretchPx / 3
                    icon: Status.cellIcon()
                    title: Status.cell ? (Status.cell.operator || "Móvil") : "Móvil"
                    subtitle: !Status.cell ? "Sin módem"
                            : [Status.cell.tech, Status.cell.roaming ? "itinerancia" : "",
                               Status.cell.state === "connected" ? "datos" : ""]
                              .filter(s => s).join(" · ")
                    active: Status.cell && Status.cell.state === "connected"
                    toggleable: false
                }
                Tile {
                    Layout.fillWidth: true
                    stretch: panel.stretchPx / 3
                    icon: Status.rotationLocked ? "screen_lock_portrait" : "screen_rotation"
                    title: "Rotación"
                    subtitle: Status.rotationLocked ? "Bloqueada" : "Automática"
                    active: !Status.rotationLocked
                    onToggled: Status.setRotationLocked(!Status.rotationLocked)
                }
                Tile {
                    Layout.fillWidth: true
                    stretch: panel.stretchPx / 3
                    icon: "qr_code_scanner"
                    title: "Código QR"
                    subtitle: "Próximamente"
                    toggleable: false
                }
            }

            // Below: brightness and volume (tall sliders) on the left, the
            // power buttons stacked on the right. Restart and power off ask
            // for a second tap, so a stray touch cannot do them.
            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                uniformCellSizes: true

                RowLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 8
                    VSlider {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        icon: "light_mode"
                        value: Status.brightness
                        onMoved: v => Status.setBrightness(v)
                    }
                    VSlider {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        icon: Status.muted || Status.volume === 0 ? "volume_off" : "volume_up"
                        value: Status.volume
                        onMoved: v => Status.setVolume(v)
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    Repeater {
                        model: [
                            { key: "lock",   icon: "lock",               label: "Bloquear" },
                            { key: "reboot", icon: "restart_alt",        label: "Reiniciar" },
                            { key: "off",    icon: "power_settings_new", label: "Apagar" },
                        ]
                        delegate: Rectangle {
                            required property var modelData
                            readonly property bool armed: panel.confirmKey === modelData.key
                            Layout.fillWidth: true
                            implicitHeight: 48 + panel.stretchPx / 3
                            radius: 24
                            color: armed ? Theme.accent : Theme.tile
                            Behavior on color { ColorAnimation { duration: Theme.animFast } }
                            scale: ptap.pressed ? 0.94 : 1
                            Behavior on scale { NumberAnimation { duration: Theme.animFast } }
                            Row {
                                anchors.centerIn: parent
                                spacing: 6
                                Icon { text: modelData.icon; font.pixelSize: 18; anchors.verticalCenter: parent.verticalCenter }
                                Label {
                                    text: armed ? "¿Seguro?" : modelData.label
                                    font.pixelSize: 12
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                            }
                            TapHandler {
                                id: ptap
                                onTapped: panel.power(modelData.key)
                            }
                        }
                    }
                }
            }
        }
    }

    // ── The clock: from the bar (small, left) to the card (big) ─────────
    // Two labels on the same path, the bar's style fading out and the
    // card's fading in, so it grows and melts into the big clock.
    readonly property real fromX: Theme.barPad
    readonly property real fromY: (Theme.barHeight + Theme.barTop - smallClock.implicitHeight) / 2
    // the big clock's place in the card (the card's own scale is 1 when open)
    readonly property real toX: sheet.x + card.x + clockCol.x + bigClock.x
    readonly property real toY: sheet.y + card.y + clockCol.y + bigClock.y
    readonly property real _c: Math.min(1, panel.shown)
    readonly property real clockT: _c * _c * (3 - 2 * _c)   // smoothstep
    readonly property real bigRatio: 44 / Theme.barFontSize
    Item {
        visible: panel.shown > 0
        x: panel.fromX + (panel.toX - panel.fromX) * panel.clockT
        y: panel.fromY + (panel.toY - panel.fromY) * panel.clockT
        Label {
            id: smallClock
            text: Qt.formatDateTime(Status.now, "HH:mm")
            font.family: Theme.barFont      // as in the bar
            font.pixelSize: Theme.barFontSize
            transformOrigin: Item.TopLeft
            scale: 1 + (panel.bigRatio - 1) * panel.clockT
            opacity: 1 - panel.clockT
        }
        Label {
            text: Qt.formatDateTime(Status.now, "HH:mm")
            font.pixelSize: 44
            font.weight: Font.Light
            transformOrigin: Item.TopLeft
            scale: 1 / panel.bigRatio + (1 - 1 / panel.bigRatio) * panel.clockT
            opacity: panel.clockT
        }
    }


    // a pull that ended without its "let go" (the touch grab lost): never
    // stay half open, invisible, covering the screen and the gestures
    Timer {
        interval: 700; repeat: true
        running: !panel.dragging && panel.progress > 0 && panel.progress < 0.98
                 && !openAnim.running && !closeAnim.running
        onTriggered: panel.close()
    }

    // ── Power buttons ───────────────────────────────────────────────────
    property string confirmKey: ""
    property bool confirmOff: false
    onConfirmOffChanged: if (!confirmOff) confirmKey = ""
    Timer { id: disarm; interval: 3000; onTriggered: panel.confirmKey = "" }
    function power(key) {
        if (key === "lock") { close(); Status.lock(); return }
        if (confirmKey !== key) { confirmKey = key; confirmOff = true; disarm.restart(); return }
        close()
        if (key === "reboot") Status.reboot()
        else Status.poweroff()
    }
}
