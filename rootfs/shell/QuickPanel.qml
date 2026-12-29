// Quick settings, in two stages, pulled down from the right part of the
// status bar (right of the island), or with a swipe down on an empty place
// of the home screen (Home.qml hands it over).
//
//   stage 1 (progress 1): the bar stays, on the blur, two rows of
//     buttons:  USB · Wi‑Fi · Datos · Tailscale
//               Linterna · Bluetooth · Traductor · Rotación
//   stage 2 (progress 2): keep pulling and the card grows;
//     its clock flies into a big clock with the date below; then the
//     brightness and volume sliders (side to side), the eight buttons,
//               Alarma · Grabar · Micro · QR
//               Pantalla siempre encendida · Carga hasta el 80 %
//     and at the very bottom of the screen a row of its own, with
//     a bar that opens what fastfetch says (FetchPanel.qml) and round buttons: the profile picture, the settings (SettingsPanel.qml) and
//     power: Bloquear, Reiniciar, Apagar (PowerMenu.qml)
//     A long press and a drag move any button but those two
//     (QuickOrder.qml)
//
// Follows the finger all the way; let go and it settles on the nearest
// stage in the direction you were pulling. Elastic: it springs into
// stage 1, and past stage 2 it stretches (rubber band) and springs back.
// Push it up the same way, tap outside or swipe back to close.
//
// Behind it the screen blurs as it comes down: a still capture of the
// screen (taken when the pull starts, before anything of the panel is
// drawn) blurred by the progress.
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

    // 0 hidden, 1 first stage, 2 full; past 2 the card stretches.
    property real progress: 0
    readonly property real stretchPx: Math.max(0, progress - 2) * 200
    property bool dragging: false
    readonly property bool expanded: progress > 0
    property bool off: false     // the "tarjeta" and "neo" themes use QuickPanelCard.qml
    onOffChanged: if (off) { dragging = false; goTo(0) }

    // ── Stages, as drawn (gated by the screen capture, see shown) ───────
    property int _target: 0
    // springing into stage 1 from above the screen: the overshoot only
    // pushes the card a little further down, it does not start stage 2
    readonly property bool bouncing1: springAnim.running && _target === 1
    readonly property real p1: Math.min(1, shown)                                   // stage 1 0..1
    readonly property real e: bouncing1 ? 0 : Math.max(0, Math.min(1, shown - 1))   // stage 2 0..1
    readonly property real bounceDy: bouncing1 ? (shown - 1) * 70 : 0
    onP1Changed: if (!off || expanded) Status.quickPanel = p1    // the bar and island fade out from the start

    SpringAnimation { id: springAnim; target: panel; property: "progress"
                      spring: 3.2; damping: 0.32; mass: 1; epsilon: 0.002 }
    NumberAnimation { id: easeAnim; target: panel; property: "progress"
                      duration: Theme.animNormal; easing.type: Easing.OutCubic }
    function goTo(t) {
        springAnim.stop(); easeAnim.stop()
        _target = t
        if (t === 0) { tileCancel(); powerMenu.dismiss(); fetchPanel.dismiss(); profilePanel.dismiss(); wifiPanel.dismiss(); btPanel.dismiss(); tsPanel.dismiss(); hyprPanel.dismiss(); torchFader.dismiss() }
        // opening (into stage 1 from above, or into stage 2) bounces
        if (t === 2 || (t === 1 && progress < 1)) { springAnim.to = t; springAnim.restart() }
        else { easeAnim.to = t; easeAnim.restart() }
    }

    function refresh() {
        Status.refreshWifi(); Status.refreshBrightness(); Status.refreshRotation()
        Status.refreshUsb(); Status.refreshTailscale(); Status.refreshData()
        Torch.refresh()
        fetchPanel.refresh()
    }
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
    function open()   { opening(); goTo(1) }
    function openFull() { opening(); goTo(2) }
    function close()  { goTo(0) }
    // the Wi-Fi panel (IPC): open stage 1, then grow it out of its button
    function openWith(id) {     // the stage where that button is
        QuickOrder.ids.indexOf(id) < QuickOrder.main ? open() : openFull()
    }
    function openWifi() { openWith("wifi"); wifiLater.restart() }
    Timer { id: wifiLater; interval: 450; onTriggered: wifiPanel.openFrom(panel.tileOf("wifi")) }
    function openBluetooth() { openWith("bt"); btLater.restart() }
    Timer { id: btLater; interval: 450; onTriggered: btPanel.openFrom(panel.tileOf("bt")) }
    function openTailscale() { openWith("tailscale"); tsLater.restart() }
    Timer { id: tsLater; interval: 450; onTriggered: tsPanel.openFrom(panel.tileOf("tailscale")) }
    property string setPage: "home"     // the page of the settings to open at once, by IPC
    function openSettings(page = "home") { setPage = page; openFull(); hyprLater.restart() }
    Timer { id: hyprLater; interval: 600; onTriggered: { hyprPanel.openFrom(hyprButton)
                                                         hyprPanel.showPage(panel.setPage) } }
    // a button's own panel is up; the card gives way (subE) only to those of its own buttons
    readonly property bool subShown: wifiPanel.shown || btPanel.shown || tsPanel.shown || hyprPanel.shown || powerMenu.shown || fetchPanel.shown || profilePanel.shown || torchFader.shown
    readonly property real subE: Math.max(wifiPanel.e, btPanel.e, tsPanel.e)

    function toggle() { expanded ? close() : open() }
    // the back gesture: out of a button's panel first, then close
    function back() {
        if (torchFader.isOpen) torchFader.dismiss()
        else if (powerMenu.isOpen) powerMenu.close()
        else if (fetchPanel.isOpen) fetchPanel.close()
        else if (profilePanel.isOpen) profilePanel.back()
        else if (wifiPanel.isOpen) wifiPanel.close()
        else if (btPanel.isOpen) btPanel.close()
        else if (tsPanel.isOpen) tsPanel.close()
        else if (hyprPanel.isOpen) hyprPanel.back()      // under them: they open from it too
        else close()
    }

    // nothing of the panel is drawn until the capture of the screen is in
    // (a frame or two), so the capture never contains the panel itself
    readonly property bool snapReady: snapLoader.item ? snapLoader.item.hasContent : false
    readonly property real shown: snapReady || snapGaveUp ? progress : 0
    onProgressChanged: if (progress === 0 && !dragging) snapLoader.active = false

    // ── Dragging: finger px <-> progress ────────────────────────────────
    // stage 1 takes _d1 px (the row of buttons coming from above), stage 2
    // _d2 px (what grows above and below them); both fixed for the drag.
    property real _d1: 1
    property real _d2: 1
    property real _fromPx: 0
    function toPx(p) { return p <= 1 ? p * _d1 : _d1 + (Math.min(p, 2) - 1) * _d2 }
    function fromPx(px) {
        if (px <= 0) return 0
        if (px <= _d1) return px / _d1
        if (px <= _d1 + _d2) return 1 + (px - _d1) / _d2
        const over = (px - _d1 - _d2) / _d2          // rubber band past the end
        return 2 + 0.22 * (1 - 1 / (1 + 3 * over))
    }
    function dragStart() {
        springAnim.stop(); easeAnim.stop(); opening()
        _d1 = card8.implicitHeight + Theme.barHeight + 30
        _d2 = Math.max(120, topCol.implicitHeight + bottomCol.implicitHeight)
        _fromPx = toPx(progress)
        dragging = true
    }
    property real _lastDy: 0
    function dragMove(dy) { _lastDy = dy; progress = fromPx(_fromPx + dy) }
    // let go: past a quarter of a stage in the direction pulled, go on to
    // the next one; less, back to where it was
    function dragEnd() {
        if (!dragging) return       // once per drag (let go and cancel both end it)
        dragging = false
        const f = progress
        let t
        if (f >= 2) t = 2
        else if (_lastDy > 0) t = f - Math.floor(f) > 0.25 ? Math.ceil(f) : Math.floor(f)
        else t = Math.ceil(f) - f > 0.25 ? Math.floor(f) : Math.ceil(f)
        goTo(Math.max(0, Math.min(2, t)))
    }

    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    // Over the on-screen keyboard, which it covers with its blur: they share
    // the Overlay layer and nx769j.lua gives this one a higher order. While
    // a password or PIN is typed here it goes down a layer, under the keyboard.
    readonly property bool typing: wifiPanel.typing || btPanel.typing || profilePanel.typing
    WlrLayershell.layer: typing ? WlrLayer.Top : WlrLayer.Overlay
    WlrLayershell.namespace: "nx769j-quick-settings"
    TouchLog { name: "nx769j-quick-settings" }   // press log (TouchLog.qml)
    // the Wi-Fi panel's password and the Bluetooth PIN need the keyboard
    WlrLayershell.keyboardFocus: typing ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
    mask: Region { item: panel.expanded ? scrim : panel.off ? null : pullZone }

    // Right part of the status bar: pull down here to open.
    Item {
        id: pullZone
        anchors { top: parent.top; right: parent.right }
        width: parent.width - Theme.islandRight(parent.width)     // from the island on
        // bar hidden: only a thin strip at the top edge, not to cover the app
        height: Status.islandOpen ? 0 : Status.barHidden ? Theme.edgePull : Theme.barHeight + 6
        QuickDrag { panel: panel }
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
    // It starts at the bar's lower edge and, as the finger pulls, that edge
    // rises until the blur has the whole screen at stage 1.
    Item {
        id: behind
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        height: parent.height - Theme.barHeight * (1 - panel.p1)
        clip: true
        MultiEffect {
            x: 0; y: behind.height - panel.height     // the screen, in place
            width: panel.width; height: panel.height
            source: snapLoader.item
            visible: panel.snapReady && panel.shown > 0
            autoPaddingEnabled: false
            blurEnabled: true
            blurMax: 64
            blurMultiplier: 0.6
            blur: panel.p1
        }
        Rectangle {
            anchors.fill: parent
            color: Theme.pick("#000000", Theme.panelBack)
            opacity: Theme.pick(0.5, 1) * panel.p1
        }
    }

    Rectangle {
        id: scrim
        anchors.fill: parent
        color: "transparent"    // input only: the dimming is drawn above
        TapHandler {
            enabled: panel.expanded && !panel.subShown
            onTapped: eventPoint => {
                const p = scrim.mapToItem(sheet, eventPoint.position)
                const q = scrim.mapToItem(lastRow, eventPoint.position)
                if (!sheet.contains(p) && !lastRow.childAt(q.x, q.y)) panel.close()
            }
        }
        QuickDrag { panel: panel; enabled: panel.expanded && !panel.subShown }   // pull on anywhere, not only on the card
    }

    // ── The buttons, and dragging them ──────────────────────────────────
    // Each place (QuickSlot.qml) loads the button that QuickOrder.qml puts there.
    // A long press lifts a button; dragged, the others make room and a copy
    // follows the finger (ghost, below). The order changes when it is let
    // go: until then the pressed button must live, it holds the touch.
    QtObject {
        id: tiles
        property Component usb: Component {
            QuickTile {
                stretch: panel.tileStretch; ratio: panel.tileRatio
                icon: "usb-bold"
                label: "USB"
                active: Status.usbLinked
                onTapped: if (Status.usbLinked) Status.copyUsbSsh()   // "ssh user@addr" for the laptop
            }
        }
        property Component wifi: Component {
            QuickTile {
                id: wifiTile
                stretch: panel.tileStretch; ratio: panel.tileRatio
                kind: "white"
                glyph: Component {
                    WifiIcon {
                        implicitWidth: 40; implicitHeight: 40
                        powered: Status.wifiPowered
                        bars: Status.wifiBars()
                        color: wifiTile.ink
                        Behavior on color { ColorAnimation { duration: 140 } }
                    }
                }
                label: Status.wifiPowered && Status.wifi
                       ? Status.wifi.ssid.replace(/\\x20/g, " ").trim() : "Wi‑Fi"
                active: Status.wifiPowered
                onTapped: Status.setWifi(!Status.wifiPowered)
                holdable: true
                onHeld: wifiPanel.openFrom(wifiTile)
            }
        }
        property Component cell: Component {
            QuickTile {
                id: cellTile
                stretch: panel.tileStretch; ratio: panel.tileRatio
                kind: "white"
                glyph: Component {
                    CellIcon {
                        implicitWidth: 40; implicitHeight: 40
                        powered: Status.cellOn
                        bars: Status.cellBars()
                        color: cellTile.ink
                        Behavior on color { ColorAnimation { duration: 140 } }
                    }
                }
                label: Status.cell && Status.cell.tech ? "Datos " + Status.cell.tech : "Datos"
                // an older nx769j-mobile-data without the switch: shows state only
                active: Status.dataSwitch ? Status.dataOn
                                          : Status.cell !== null && Status.cell.state === "connected"
                onTapped: Status.setData(!Status.dataOn)
            }
        }
        property Component tailscale: Component {
            QuickTile {
                stretch: panel.tileStretch; ratio: panel.tileRatio
                kind: "vpn"
                id: tsTile
                glyph: Component {
                    TailscaleIcon {
                        dot: 9; gap: 5
                        connecting: Status.tailscaleConnecting
                        color: tsTile.ink
                        Behavior on color { ColorAnimation { duration: 140 } }
                    }
                }
                label: "Tailscale"
                available: Status.tailscaleInstalled
                active: Status.tailscaleUp || Status.tailscaleConnecting
                onTapped: Status.setTailscale(!Status.tailscaleUp)
                holdable: true
                onHeld: tsPanel.openFrom(tsTile)
            }
        }
        property Component torch: Component {
            QuickTile {
                stretch: panel.tileStretch; ratio: panel.tileRatio
                id: torchTile
                icon: "flashlight-bold"
                label: "Linterna"
                available: Torch.available
                active: Torch.on
                onTapped: Torch.set(!Torch.on)
                fader: true                 // TorchFader.qml
                opacity: torchFader.shown ? 0 : available || Theme.neo ? 1 : 0.4
                onFaderBegin: p => torchFader.begin(torchTile, p)
                onFaderMove: p => torchFader.move(p)
                onFaderEnd: cancelled => cancelled ? torchFader.cancel() : torchFader.end()
            }
        }
        property Component bt: Component {
            QuickTile {
                id: btTile
                stretch: panel.tileStretch; ratio: panel.tileRatio
                kind: "white"
                glyph: Component {
                    BtIcon {
                        implicitWidth: 40; implicitHeight: 40
                        powered: Status.btOn
                        color: btTile.ink
                        Behavior on color { ColorAnimation { duration: 140 } }
                    }
                }
                label: Status.btDevice ? Status.btDevice.name : "Bluetooth"
                active: Status.btOn
                onTapped: Status.setBluetooth(!Status.btOn)
                holdable: true
                onHeld: btPanel.openFrom(btTile)
            }
        }
        property Component translate: Component {
            QuickTile {
                stretch: panel.tileStretch; ratio: panel.tileRatio
                icon: "translate-bold"
                label: "Traductor"
                available: false        // no translator app yet
            }
        }
        property Component rotation: Component {
            QuickTile {
                stretch: panel.tileStretch; ratio: panel.tileRatio
                id: rotTile
                glyph: Component {
                    RotateIcon {
                        implicitWidth: 40; implicitHeight: 40
                        powered: !Status.rotationLocked
                        color: rotTile.ink
                        Behavior on color { ColorAnimation { duration: 140 } }
                    }
                }
                label: "Rotación"
                active: !Status.rotationLocked
                onTapped: Status.setRotationLocked(!Status.rotationLocked)
            }
        }
        property Component alarm: Component {
            QuickTile {
                stretch: panel.tileStretch; ratio: panel.tileRatio
                icon: "alarm-bold"; label: "Alarma"
                available: false
            }
        }
        property Component record: Component {
            QuickTile {
                stretch: panel.tileStretch; ratio: panel.tileRatio
                icon: "record-bold"; label: "Grabar"
                // draw the area and it starts; again: it stops (Recorder.qml)
                active: Recorder.active
                onTapped: {
                    if (Recorder.active) Recorder.stop()
                    else { panel.close(); Recorder.choose() }
                }
            }
        }
        property Component mic: Component {
            QuickTile {
                stretch: panel.tileStretch; ratio: panel.tileRatio
                id: micTile
                glyph: Component {
                    MicIcon {
                        implicitWidth: 40; implicitHeight: 40
                        powered: !Status.micMuted
                        color: micTile.ink
                        Behavior on color { ColorAnimation { duration: 140 } }
                    }
                }
                label: "Micro"
                available: Status.source !== null
                active: !Status.micMuted
                onTapped: Status.setMicMuted(!Status.micMuted)
            }
        }
        property Component qr: Component {
            QuickTile {
                stretch: panel.tileStretch; ratio: panel.tileRatio
                icon: "qr-bold"; label: "QR"
                available: false
            }
        }
        property Component awake: Component {
            QuickTile {
                stretch: panel.tileStretch; ratio: panel.tileRatio
                id: awakeTile
                glyph: Component {
                    CupIcon {
                        implicitWidth: 40; implicitHeight: 40
                        powered: KeepAwake.on
                        color: awakeTile.ink
                        Behavior on color { ColorAnimation { duration: 140 } }
                    }
                }
                label: "Pantalla encendida"
                // no dimming, lock or suspend while on (KeepAwake.qml)
                active: KeepAwake.on
                onTapped: KeepAwake.set(!KeepAwake.on)
            }
        }
        property Component charge: Component {
            QuickTile {
                stretch: panel.tileStretch; ratio: panel.tileRatio
                id: chargeTile
                glyph: Component {
                    BarGlyph {
                        text: "\u{F0081}"       // nf-md-battery_80
                        font.pixelSize: 40
                        color: chargeTile.ink
                    }
                }
                label: "Carga hasta el 80 %"
                // stops charging at 80 % while on (ChargeLimit.qml)
                active: ChargeLimit.on
                onTapped: ChargeLimit.set(!ChargeLimit.on)
            }
        }
    }

    property string dragId: ""          // the lifted button
    property int dragFrom: -1
    property int dragTo: -1
    property bool dragOn: false         // it has moved: places show the result
    property bool dragSlide: false      // the others slide to their places
    property point dragAt               // the ghost's centre
    property var dragPlaces: []         // centres of the places in sight, by index

    function slot(i) {
        return i < QuickOrder.main ? mainSlots.itemAt(i) : moreSlots.itemAt(i - QuickOrder.main)
    }
    function tileOf(id) { return slot(QuickOrder.ids.indexOf(id)).tile }
    function tileBegin(id, p) {
        dropAnim.stop(); dropped()
        dragId = id
        dragFrom = dragTo = QuickOrder.ids.indexOf(id)
        dragAt = p
        const all = progress > 1.5       // stage 1 shows only its own eight
        dragPlaces = QuickOrder.ids.map((_, i) => {
            if (!all && i >= QuickOrder.main) return null
            const s = slot(i)
            return s.mapToItem(null, s.width / 2, s.height / 2)
        })
    }
    function tileMove(p) {
        if (dragId === "") return
        dragOn = true
        dragSlide = true
        dragAt = p
        let best = dragFrom, near = 110      // further than this from all: back home
        dragPlaces.forEach((c, i) => {
            const d = c ? Math.hypot(c.x - p.x, c.y - p.y) : Infinity
            if (d < near) { near = d; best = i }
        })
        dragTo = best
    }
    function tileEnd() {
        if (!dragOn) { dropped(); return }
        dropAnim.to = dragPlaces[dragTo] ?? dragAt
        dropAnim.restart()
    }
    function tileCancel() { dropAnim.stop(); dragTo = dragFrom; dropped() }
    function dropped() {
        const from = dragFrom, to = dragTo
        const commit = dragOn && from !== to
        // they are already drawn in their places: from here on, no movement
        dragSlide = false
        dragOn = false; dragId = ""; dragFrom = dragTo = -1
        if (commit) QuickOrder.move(from, to)
    }
    // where the button of place i is drawn during a drag
    function shownAt(i) {
        if (!dragOn || i === dragFrom) return i
        if (dragFrom < i && i <= dragTo) return i - 1
        if (dragTo <= i && i < dragFrom) return i + 1
        return i
    }
    PropertyAnimation { id: dropAnim; target: panel; property: "dragAt"
                        duration: 230; easing.type: Easing.OutCubic; onFinished: panel.dropped() }

    // each button is made once and goes from place to place (QuickSlot.qml)
    property var tilePool: ({})
    function tileObject(id) {
        if (!tilePool[id] && tiles[id]) {
            tilePool[id] = tiles[id].createObject(tileHome)
            tilePool[id].movable = true
        }
        return tilePool[id] ?? null
    }
    Item { id: tileHome; visible: false }

    readonly property int cardWidth: Math.min(width - 16, 560)

    readonly property real tileW: (card.width - 30) / 4
    // tall buttons; on its side the screen has no height for them
    readonly property real tileRatio: height < 700 ? 0.62 : 0.72
    readonly property real tileH: Math.max(56, Math.round(tileW * tileRatio))
    readonly property real tileStretch: panel.stretchPx / 4

    // The card: slides down from above the screen to just below the bar
    // (stage 1), then grows and moves up over the faded bar (stage 2).
    Item {
        id: sheet
        anchors.horizontalCenter: parent.horizontalCenter
        width: panel.cardWidth
        height: card.implicitHeight + 28
        readonly property real yOpen: Theme.barHeight + 2 + (14 - Theme.barHeight - 2) * panel.e
        y: yOpen - (1 - panel.p1) * (height + yOpen + 8) + panel.bounceDy
        visible: panel.shown > 0
        // fades in over the first 40 % of the way down (and out over the
        // last 40 % going up), so it does not just slide in out of nowhere
        // ... and fades away while it turns into the Wi-Fi / Bluetooth panel
        opacity: Math.min(1, panel.p1 / 0.4) * (1 - Math.min(1, panel.subE * 1.6))
        scale: 0.94 + 0.06 * Math.min(1, panel.p1 / 0.4)
        transformOrigin: Item.Top

        // no background: the buttons sit on the blurred screen. The Wi-Fi and
        // Bluetooth panels (long press) keep their own black one.

        QuickDrag { panel: panel; enabled: panel.dragId === "" && !panel.subShown }

        ColumnLayout {
            id: card
            x: 14; y: 14
            width: panel.cardWidth - 28
            spacing: 0

            // ── Stage 2, above the buttons: clock, date, sliders ────────
            Item {
                id: sectTop
                Layout.fillWidth: true
                Layout.preferredHeight: topCol.implicitHeight * panel.e
                clip: panel.e < 1 && !panel.dragOn      // open: a pressed button grows past it; one may be moving to another row
                opacity: panel.e
                ColumnLayout {
                    id: topCol
                    width: parent.width
                    y: parent.height - implicitHeight     // revealed from its bottom up
                    spacing: 10

                    // the big clock and the date
                    RowLayout {
                        id: clockRow
                        Layout.fillWidth: true
                        Layout.leftMargin: 6
                        Layout.rightMargin: 10
                        spacing: 16
                        ColumnLayout {
                            id: clockCol
                            Layout.alignment: Qt.AlignVCenter
                            spacing: 12
                            Item {
                                // its place only, as tall as the digits: the
                                // flying clock (below) is drawn here
                                id: bigClock
                                Layout.topMargin: 10
                                implicitWidth: flyClock.implicitWidth
                                implicitHeight: panel.bigInk
                            }
                            Text {
                                id: dateText
                                text: Status.now.toLocaleDateString(Qt.locale("es_ES"), "dddd d 'de' MMMM")
                                font.family: Theme.barFont
                                font.pixelSize: 15
                                color: Theme.qsInk      // readable on the blur
                            }
                        }
                        Item { Layout.fillWidth: true }
                    }
                    SectionCard {
                        shownIn: panel.e > 0.3
                        order: 0
                        PillSlider {
                            Layout.fillWidth: true
                            stretch: panel.tileStretch / 2
                            value: Status.brightness
                            onMoved: v => Status.setBrightness(v)
                        }
                        // (volume: hardware keys + VolumeOsd.qml on the right edge)
                    }
                    Item { implicitHeight: 2 }   // + spacing: gap above the buttons
                }
            }

            // ── Stage 1: the eight buttons ──────────────────────────────
            SectionCard {
              id: card8
              shownIn: panel.p1 > 0.3
              GridLayout {
                id: grid8
                Layout.fillWidth: true
                columns: 4
                columnSpacing: 10
                rowSpacing: 10
                uniformCellWidths: true

                Repeater { id: mainSlots; model: QuickOrder.main; QuickSlot { qp: panel } }
              }
            }

            // ── Stage 2, below the buttons: more ─────────────────────────
            Item {
                id: sectBottom
                Layout.fillWidth: true
                Layout.preferredHeight: bottomCol.implicitHeight * panel.e
                clip: panel.e < 1 && !panel.dragOn      // open: a pressed button grows past it; one may be moving to another row
                opacity: panel.e
                ColumnLayout {
                    id: bottomCol
                    width: parent.width
                    spacing: 10
                    Item { implicitHeight: 0 }   // + spacing: gap below the buttons

                    SectionCard {
                      shownIn: panel.e > 0.3
                      order: 1
                      GridLayout {
                        Layout.fillWidth: true
                        // on its side there is no height for another row
                        columns: panel.height < 700 ? Math.max(4, moreSlots.model) : 4
                        columnSpacing: 10
                        rowSpacing: 10
                        uniformCellWidths: true
                        Repeater {
                            id: moreSlots
                            model: QuickOrder.ids.length - QuickOrder.main
                            QuickSlot { qp: panel; first: QuickOrder.main }
                        }
                      }
                    }

                    Item { implicitHeight: 0 }
                }
            }
        }
    }

    // ── Stage 2, the last row, at the very bottom of the screen ─────────
    Item {
        id: lastRow
        x: sheet.x + 14
        width: panel.cardWidth - 28
        height: 60
        y: panel.height - Theme.navHeight - 14 - height + 30 * (1 - panel.e)
        visible: panel.e > 0
        opacity: panel.e * (1 - Math.min(1, panel.subE * 1.6))
        QuickDrag { panel: panel; enabled: !panel.subShown }
        QuickRound {
            id: powerButton
            opacity: powerMenu.shown ? 0 : 1
            anchors.right: parent.right
            size: 60
            ready: panel.e >= 0.9 && !panel.subShown
            onTapped: powerMenu.open()
            SymIcon { anchors.centerIn: parent; name: "shutdown-bold"; size: 38; color: powerButton.ink }
        }
        QuickRound {     // the phone's settings, grown out of it
            id: hyprButton
            opacity: hyprPanel.shown ? 0 : 1 - Math.max(fetchPanel.e, profilePanel.e)       // under its panel
            anchors { right: powerButton.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
            size: 50
            dark: true
            ready: panel.e >= 0.9 && !panel.subShown
            onTapped: hyprPanel.openFrom(hyprButton)
            Icon { anchors.centerIn: parent; text: "settings"; font.pixelSize: 28; color: hyprButton.ink }
        }
        QuickRound {     // the profile picture, in a ring of the button's colour: the user's own panel (ProfilePanel.qml)
            id: photoButton
            anchors { right: hyprButton.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
            size: 50
            dark: true
            opacity: fetchPanel.shown || profilePanel.shown ? 0 : 1 - hyprPanel.e
            ready: panel.e >= 0.9 && !panel.subShown
            onTapped: profilePanel.open()
            ProfilePhoto { anchors { fill: parent; margins: 7 } }
        }
        QuickRound {     // a bar over the rest of the row: what fastfetch says (FetchPanel.qml)
            id: fetchBar
            opacity: fetchPanel.shown ? 0 : 1 - Math.max(profilePanel.e, hyprPanel.e)       // its corners would show under the panel's
            anchors.verticalCenter: parent.verticalCenter
            size: 50
            width: photoButton.x - 12
            dark: true
            ready: panel.e >= 0.9 && !panel.subShown
            onTapped: fetchPanel.open()
            BarGlyph { x: 18; anchors.verticalCenter: parent.verticalCenter
                       text: "\u{F303}"; font.pixelSize: 23; color: fetchBar.ink }     // Arch
            Label { x: 54; anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - x - 44; elide: Text.ElideRight
                    text: fetchPanel.os || "Sistema"; font.pixelSize: 15; color: fetchBar.ink }
            Icon { anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                   text: "keyboard_arrow_up"; font.pixelSize: 24; color: fetchBar.ink }
        }
    }

    // ── The clock: from the bar (small, left) to the card (big) ─────────
    // Two labels on the same path, the bar's style fading out and the
    // card's fading in, so it grows and melts into the big clock.
    readonly property real fromX: Theme.barPad
    readonly property real fromY: (Theme.barHeight + Theme.barTop - smallClock.implicitHeight) / 2
    readonly property real toX: sheet.x + card.x + sectTop.x + topCol.x + clockRow.x + clockCol.x + bigClock.x
    readonly property real toY: sheet.y + card.y + sectTop.y + topCol.y + clockRow.y + clockCol.y + bigClock.y
                                 - (flyClock.baselineOffset * bigTall - bigInk)
    readonly property real clockT: e * e * (3 - 2 * e)   // smoothstep
    // the big clock: the bar's own font, but lighter and stretched upwards
    readonly property int  bigPx: 56
    readonly property real bigTall: 1.4
    readonly property real bigInk: bigMetrics.tightBoundingRect.height * bigTall   // a digit's height
    TextMetrics { id: bigMetrics; font: flyClock.font; text: "0" }
    readonly property real bigRatio: bigPx * bigTall / Theme.barFontSize
    // one width for both while they fade into each other
    readonly property real clockW: smallClock.implicitWidth + (flyClock.implicitWidth - smallClock.implicitWidth) * clockT
    Item {
        visible: panel.shown > 0     // in stage 1 it is the bar's clock, in its place
        x: panel.fromX + (panel.toX - panel.fromX) * panel.clockT
        y: panel.fromY + (panel.toY - panel.fromY) * panel.clockT
        Text {
            id: smallClock
            // both labels on one baseline all the way
            y: (flyClock.baselineOffset * panel.bigTall - baselineOffset * panel.bigRatio) * panel.clockT
            text: Qt.formatDateTime(Status.now, "HH:mm")
            font.family: Theme.barFont      // as in the bar
            font.pixelSize: Theme.barFontSize
            font.weight: Font.DemiBold
            color: Theme.fg
            transform: Scale {
                xScale: panel.clockW / Math.max(1, smallClock.implicitWidth)
                yScale: 1 + (panel.bigRatio - 1) * panel.clockT
            }
            opacity: 1 - panel.clockT
        }
        Text {
            id: flyClock
            y: (smallClock.baselineOffset - baselineOffset * panel.bigTall / panel.bigRatio) * (1 - panel.clockT)
            text: Qt.formatDateTime(Status.now, "HH:mm")
            font.family: Theme.barFont
            font.pixelSize: panel.bigPx
            font.weight: Font.Normal
            color: Theme.fg
            transform: Scale {
                xScale: panel.clockW / Math.max(1, flyClock.implicitWidth)
                yScale: panel.bigTall * (1 / panel.bigRatio + (1 - 1 / panel.bigRatio) * panel.clockT)
            }
            opacity: panel.clockT
        }
    }

    // ── The bar's icons, sharp on the blur ──────────────────────────────
    // With stage 2 they come down to the date's line, a little bigger, their
    // right end over the slider's; a button's own panel takes their place.
    BarIcons {
        id: barIcons
        visible: panel.shown > 0 && opacity > 0
        opacity: 1 - panel.e * Math.min(1, panel.subE * 1.6)
        numberK: panel.p1
        readonly property real barY: (Theme.barHeight + Theme.barTop - height) / 2
        readonly property real dateY: sheet.y + card.y + sectTop.y + topCol.y + clockRow.y + clockCol.y
                                      + dateText.y + (dateText.height - height) / 2
        readonly property real endX: sheet.x + sheet.width - 14 - 6     // the slider's end
        x: panel.width - Theme.barPad + (endX - panel.width + Theme.barPad) * panel.clockT - width
        y: barY + (dateY - barY) * panel.clockT
        scale: 1 + 0.2 * panel.clockT
        transformOrigin: Item.Right
    }

    // The bar's cup, by the clock; with stage 2 it goes over to the icons on
    // the right, first of them: one fades out, the other in
    BarGlyph {
        visible: KeepAwake.on && panel.shown > 0 && opacity > 0
        opacity: 1 - Math.min(1, panel.e / 0.3)
        text: "\u{F0176}"                                   // coffee
        x: panel.fromX + (panel.toX - panel.fromX) * panel.clockT + panel.clockW + 6
        y: (Theme.barHeight + Theme.barTop - height) / 2
    }
    BarGlyph {
        visible: KeepAwake.on && panel.shown > 0 && opacity > 0
        opacity: Math.max(0, (panel.e - 0.3) / 0.7) * barIcons.opacity
        text: "\u{F0176}"
        x: barIcons.x + barIcons.width * (1 - barIcons.scale) - 10 - width
        y: barIcons.y + (barIcons.height - height) / 2
        scale: barIcons.scale
        transformOrigin: Item.Right
    }

    // ── The button under the finger ─────────────────────────────────────
    Loader {
        id: ghost
        active: panel.dragId !== ""      // ready before it is needed
        visible: panel.dragOn
        enabled: false
        width: panel.tileW; height: panel.tileH
        x: panel.dragAt.x - width / 2
        y: panel.dragAt.y - height / 2
        sourceComponent: tiles[panel.dragId] ?? null
        scale: dropAnim.running ? 1 : 1.12
        Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
    }

    // ── Long press on the torch: its level ──────────────────────────────
    TorchFader { id: torchFader }

    // ── Long press on Wi-Fi: its own panel, grown out of the button ─────
    WifiPanel {
        z: 1        // over the settings, which open it too
        id: wifiPanel
        // it becomes the card itself
        toX: sheet.x
        toW: panel.cardWidth
        toY: sheet.y
        tileW: panel.tileW
        tileH: panel.tileH
    }
    // ── and on Bluetooth ────────────────────────────────────────────────
    BtPanel {
        z: 1
        id: btPanel
        toX: sheet.x
        toW: panel.cardWidth
        toY: sheet.y
        tileW: panel.tileW
        tileH: panel.tileH
    }
    // ── and on Tailscale ────────────────────────────────────────────────
    TailscalePanel {
        z: 1
        id: tsPanel
        toX: sheet.x
        toW: panel.cardWidth
        toY: sheet.y
        tileW: panel.tileW
        tileH: panel.tileH
    }
    // ── a tap on the cog: the phone's settings ──────────────────────────────────
    SettingsPanel {
        id: hyprPanel
        toX: lastRow.x
        toW: powerButton.x - 12        // the power button stays in sight
        toBottom: lastRow.y + hyprButton.y + hyprButton.height
        topLimit: sheet.y
        facts: fetchPanel.rows
        cover: Math.max(wifiPanel.e, btPanel.e, tsPanel.e, profilePanel.e)
        onAsk: (what, from) => {
            if (what === "wifi") wifiPanel.openFrom(from)
            else if (what === "bt") btPanel.openFrom(from)
            else if (what === "tailscale") tsPanel.openFrom(from)
            else if (what === "profile") profilePanel.open()
            else {
                panel.close()
                if (what === "lock") Status.lock()
                else if (what === "updates") Updates.install()
                else if (what === "wallpapers") wallLater.restart()
            }
        }
    }
    Timer { id: wallLater; interval: 350; onTriggered: Status.wallpapersAsked() }

    // a pull that ended without its "let go" (the touch grab lost): never
    // stay between stages, invisible or covering the screen and gestures
    Timer {
        interval: 700; repeat: true
        running: !panel.dragging && !springAnim.running && !easeAnim.running
                 && panel.progress > 0 && Math.abs(panel.progress - Math.round(panel.progress)) > 0.02
        onTriggered: panel.goTo(Math.max(0, Math.min(2, Math.round(panel.progress))))
    }
    // the USB cable can come and go while it is open
    Timer {
        interval: 2000; repeat: true
        running: panel.expanded
        onTriggered: Status.refreshUsb()
    }

    // ── The bar beside them: fastfetch ──────────────────────────────────
    FetchPanel { id: fetchPanel; button: fetchBar; boxWidth: powerButton.x - 12 }     // the power button stays in sight

    // ── The profile picture: the user's own panel ────────────────────────
    ProfilePanel { id: profilePanel; button: photoButton; boxX: lastRow.x; boxWidth: powerButton.x - 12; onLeave: panel.close() }

    // ── Power button: its options ───────────────────────────────────────
    PowerMenu {
        id: powerMenu
        button: powerButton
        onChosen: key => {
            panel.close()
            if (key === "lock") Status.lock()
            else if (key === "reboot") Status.reboot()
            else Status.poweroff()
        }
    }
}
