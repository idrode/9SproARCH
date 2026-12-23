// Quick settings, in two stages, pulled down from the right part of the
// status bar (right of the island).
//
//   stage 1 (progress 1): the bar stays, on the blur, two rows of
//     buttons:  USB · Wi‑Fi · Datos · Tailscale
//               Linterna · Bluetooth · Traductor · Rotación
//   stage 2 (progress 2): keep pulling and the card grows;
//     its clock flies into a big clock with the date below; then the
//     brightness and volume sliders (side to side), the eight buttons,
//               Alarma · Grabar · Micro · QR
//               Pantalla siempre encendida
//               Bloquear · Reiniciar · Apagar  (always last, alone)
//     and between the clock and the slider, a row for Hyprland (its options;
//     in landscape, beside the clock).
//     A long press and a drag move any button but the power ones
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

    // ── Stages, as drawn (gated by the screen capture, see shown) ───────
    property int _target: 0
    // springing into stage 1 from above the screen: the overshoot only
    // pushes the card a little further down, it does not start stage 2
    readonly property bool bouncing1: springAnim.running && _target === 1
    readonly property real p1: Math.min(1, shown)                                   // stage 1 0..1
    readonly property real e: bouncing1 ? 0 : Math.max(0, Math.min(1, shown - 1))   // stage 2 0..1
    readonly property real bounceDy: bouncing1 ? (shown - 1) * 70 : 0
    onP1Changed: Status.quickPanel = p1    // the bar and island fade out from the start

    SpringAnimation { id: springAnim; target: panel; property: "progress"
                      spring: 3.2; damping: 0.32; mass: 1; epsilon: 0.002 }
    NumberAnimation { id: easeAnim; target: panel; property: "progress"
                      duration: Theme.animNormal; easing.type: Easing.OutCubic }
    function goTo(t) {
        springAnim.stop(); easeAnim.stop()
        _target = t
        if (t === 0) { tileCancel(); confirmKey = ""; wifiPanel.dismiss(); btPanel.dismiss(); tsPanel.dismiss(); hyprPanel.dismiss() }
        // opening (into stage 1 from above, or into stage 2) bounces
        if (t === 2 || (t === 1 && progress < 1)) { springAnim.to = t; springAnim.restart() }
        else { easeAnim.to = t; easeAnim.restart() }
    }

    function refresh() {
        Status.refreshWifi(); Status.refreshBrightness(); Status.refreshRotation()
        Status.refreshUsb(); Status.refreshTailscale(); Status.refreshData()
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
        const i = QuickOrder.ids.indexOf(id) - QuickOrder.top
        i >= 0 && i < QuickOrder.main ? open() : openFull()
    }
    function openWifi() { openWith("wifi"); wifiLater.restart() }
    Timer { id: wifiLater; interval: 450; onTriggered: wifiPanel.openFrom(panel.tileOf("wifi")) }
    function openBluetooth() { openWith("bt"); btLater.restart() }
    Timer { id: btLater; interval: 450; onTriggered: btPanel.openFrom(panel.tileOf("bt")) }
    function openTailscale() { openWith("tailscale"); tsLater.restart() }
    Timer { id: tsLater; interval: 450; onTriggered: tsPanel.openFrom(panel.tileOf("tailscale")) }
    property int hyprPage: -1           // a page of it to open at once, by IPC
    function openHyprland(page = -1) { hyprPage = page; openWith("hypr"); hyprLater.restart() }
    Timer { id: hyprLater; interval: 600; onTriggered: { hyprPanel.openFrom(panel.tileOf("hypr"))
                                                         if (panel.hyprPage >= 0) hyprPanel.showPage(panel.hyprPage) } }
    // a button's own panel (Wi-Fi, Bluetooth, Tailscale, Hyprland) is up: the card gives way to it
    readonly property bool subShown: wifiPanel.shown || btPanel.shown || tsPanel.shown || hyprPanel.shown
    readonly property real subE: Math.max(wifiPanel.e, btPanel.e, tsPanel.e, hyprPanel.e)

    function toggle() { expanded ? close() : open() }
    // the back gesture: out of a button's panel first, then close
    function back() {
        if (hyprPanel.isOpen) hyprPanel.back()
        else if (wifiPanel.isOpen) wifiPanel.close()
        else if (btPanel.isOpen) btPanel.close()
        else if (tsPanel.isOpen) tsPanel.close()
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
    WlrLayershell.layer: WlrLayer.Overlay       // over the on-screen keyboard
    WlrLayershell.namespace: "nx769j-quick-settings"
    TouchLog { name: "nx769j-quick-settings" }   // press log (TouchLog.qml)
    // the Wi-Fi panel's password and the Bluetooth PIN need the keyboard
    WlrLayershell.keyboardFocus: wifiPanel.typing || btPanel.typing ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
    mask: Region { item: panel.expanded ? scrim : pullZone }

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
                if (!sheet.contains(p)) panel.close()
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
        property Component hypr: Component {
            QuickTile {     // Hyprland's options: a menu grown out of it
                id: hyprTile
                stretch: panel.tileStretch
                kind: "action"
                label: "Hyprland"
                glyph: Component {
                    BarGlyph {
                        text: "\u{F359}"        // nf-linux-hyprland
                        font.pixelSize: 32
                        color: hyprTile.ink
                        style: Text.Outline      // as bold as its neighbours
                        styleColor: color
                    }
                }
                onTapped: hyprPanel.openFrom(hyprTile)
            }
        }
        property Component usb: Component {
            QuickTile {
                stretch: panel.tileStretch
                icon: "usb-bold"
                label: "USB"
                active: Status.usbLinked
                onTapped: if (Status.usbLinked) Status.copyUsbSsh()   // "ssh user@addr" for the laptop
            }
        }
        property Component wifi: Component {
            QuickTile {
                id: wifiTile
                stretch: panel.tileStretch
                kind: "white"
                glyph: Component {
                    WifiIcon {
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
                stretch: panel.tileStretch
                kind: "white"
                glyph: Component {
                    CellIcon {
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
                stretch: panel.tileStretch
                kind: "vpn"
                id: tsTile
                glyph: Component {
                    TailscaleIcon {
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
                stretch: panel.tileStretch
                icon: "flashlight-bold"
                label: "Linterna"
                available: false        // no torch LED exposed by the kernel yet
            }
        }
        property Component bt: Component {
            QuickTile {
                id: btTile
                stretch: panel.tileStretch
                kind: "white"
                glyph: Component {
                    BtIcon {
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
                stretch: panel.tileStretch
                icon: "translate-bold"
                label: "Traductor"
                available: false        // no translator app yet
            }
        }
        property Component rotation: Component {
            QuickTile {
                stretch: panel.tileStretch
                id: rotTile
                glyph: Component {
                    RotateIcon {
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
                stretch: panel.tileStretch
                icon: "alarm-bold"; label: "Alarma"
                available: false
            }
        }
        property Component record: Component {
            QuickTile {
                stretch: panel.tileStretch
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
                stretch: panel.tileStretch
                id: micTile
                glyph: Component {
                    MicIcon {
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
                stretch: panel.tileStretch
                icon: "qr-bold"; label: "QR"
                available: false
            }
        }
        property Component awake: Component {
            QuickTile {
                stretch: panel.tileStretch
                id: awakeTile
                glyph: Component {
                    CupIcon {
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
    }

    property string dragId: ""          // the lifted button
    property int dragFrom: -1
    property int dragTo: -1
    property bool dragOn: false         // it has moved: places show the result
    property point dragAt               // the ghost's centre
    property var dragPlaces: []         // centres of the places in sight, by index

    function slot(i) {
        const a = QuickOrder.top, b = a + QuickOrder.main
        return i < a ? topSlots.itemAt(i) : i < b ? mainSlots.itemAt(i - a) : moreSlots.itemAt(i - b)
    }
    function tileOf(id) { return slot(QuickOrder.ids.indexOf(id)).tile }
    function tileBegin(id, p) {
        dropAnim.stop(); dropped()
        dragId = id
        dragFrom = dragTo = QuickOrder.ids.indexOf(id)
        dragAt = p
        const all = progress > 1.5       // stage 1 shows only its own eight
        dragPlaces = QuickOrder.ids.map((_, i) => {
            if (!all && (i < QuickOrder.top || i >= QuickOrder.top + QuickOrder.main)) return null
            const s = slot(i)
            return s.mapToItem(null, s.width / 2, s.height / 2)
        })
    }
    function tileMove(p) {
        if (dragId === "") return
        dragOn = true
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
                        duration: 170; easing.type: Easing.OutCubic; onFinished: panel.dropped() }

    function tileComponent(id) { return tiles[id] ?? null }

    readonly property int cardWidth: Math.min(width - 16, 560)

    readonly property real tileW: (card.width - 30) / 4
    readonly property real tileH: Math.max(56, Math.round(tileW * 0.62))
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
                clip: !panel.dragOn && !(Theme.neo && panel.e >= 1)      // a button may be moving to another row; the hard shadows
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
                                text: Status.now.toLocaleDateString(Qt.locale("es_ES"), "dddd d 'de' MMMM")
                                font.family: Theme.barFont
                                font.pixelSize: 15
                                color: Theme.qsInk      // readable on the blur
                            }
                        }
                        Item { Layout.fillWidth: true }
                        // the profile picture (already cut round); no file, no picture
                        Image {
                            id: avatar
                            Layout.alignment: Qt.AlignVCenter
                            Layout.topMargin: 10
                            visible: status === Image.Ready
                            source: "file://" + Quickshell.env("HOME") + "/.local/share/nx769j/avatar.png"
                            sourceSize: Qt.size(160, 160)
                            Layout.preferredWidth: 80
                            Layout.preferredHeight: 80
                            smooth: true
                            asynchronous: true
                            scale: 0.7 + 0.3 * Math.min(1, panel.e)
                        }
                    }
                    // the row under the clock: its buttons as wide as the others'
                    SectionCard {
                        id: topCard
                        // on its side the screen is too low for another row:
                        // it goes up to the right of the clock
                        readonly property bool beside: panel.height < 700
                        Layout.preferredHeight: beside ? 0 : implicitHeight
                        Layout.topMargin: beside ? -topCol.spacing : 0
                        shownIn: panel.e > 0.3
                        order: 0
                        Row {
                            id: topRow
                            spacing: 10
                            transform: Translate {
                                x: topCard.beside ? topCard.width - topRow.width - (avatar.visible ? 106 : 0) : 0
                                y: topCard.beside ? -topRow.height : 0
                            }
                            Repeater {
                                id: topSlots
                                model: QuickOrder.top
                                QuickSlot { qp: panel; width: (topCard.width - 30) / 4; height: implicitHeight }
                            }
                        }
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

                Repeater { id: mainSlots; model: QuickOrder.main; QuickSlot { qp: panel; first: QuickOrder.top } }
              }
            }

            // ── Stage 2, below the buttons: more, and the power buttons ─
            Item {
                id: sectBottom
                Layout.fillWidth: true
                Layout.preferredHeight: bottomCol.implicitHeight * panel.e
                clip: !panel.dragOn && !(Theme.neo && panel.e >= 1)      // a button may be moving to another row; the hard shadows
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
                            model: QuickOrder.ids.length - QuickOrder.top - QuickOrder.main
                            QuickSlot { qp: panel; first: QuickOrder.top + QuickOrder.main }
                        }
                      }
                    }

                    // Restart and power off ask for a second tap, so a
                    // stray touch cannot do them. Set apart from the
                    // toggles above (different kind of button).
                    SectionCard {
                      shownIn: panel.e > 0.3
                      order: 2
                      Layout.topMargin: 8      // the power buttons a little apart
                      RowLayout {
                        Layout.fillWidth: true
                        spacing: 10
                        uniformCellSizes: true
                        Repeater {
                            model: [
                                { key: "lock",   icon: "lock-bold",     label: "Bloquear" },
                                { key: "reboot", icon: "reboot-bold",   label: "Reiniciar" },
                                { key: "off",    icon: "shutdown-bold", label: "Apagar" },
                            ]
                            delegate: QuickTile {
                                required property var modelData
                                required property int index
                                Layout.fillWidth: true
                                implicitHeight: 60 + panel.tileStretch
                                kind: "action"
                                armed: panel.confirmKey === modelData.key
                                icon: modelData.icon
                                label: armed ? "¿Seguro?" : modelData.label
                                onTapped: panel.power(modelData.key)
                            }
                        }
                      }
                    }
                    Item { implicitHeight: 0 }
                }
            }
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

    // ── The bar's icons, sharp on the blur; gone with stage 2 ───────────
    BarIcons {
        visible: panel.shown > 0 && opacity > 0
        opacity: 1 - Math.min(1, panel.e / 0.4)
        numberK: panel.p1
        anchors { right: parent.right; rightMargin: Theme.barPad }
        y: (Theme.barHeight + Theme.barTop - height) / 2
    }

    // the bar's cup, by the clock; gone with stage 2 like the icons
    BarGlyph {
        visible: KeepAwake.on && panel.shown > 0 && opacity > 0
        opacity: 1 - Math.min(1, panel.e / 0.4)
        text: "\u{F0176}"                                   // coffee
        x: panel.fromX + smallClock.implicitWidth + 6
        y: (Theme.barHeight + Theme.barTop - height) / 2
    }

    // ── The button under the finger ─────────────────────────────────────
    Loader {
        id: ghost
        active: panel.dragOn
        enabled: false
        width: panel.tileW; height: panel.tileH
        x: panel.dragAt.x - width / 2
        y: panel.dragAt.y - height / 2
        sourceComponent: tiles[panel.dragId] ?? null
        scale: dropAnim.running ? 1 : 1.12
        Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
    }

    // ── Long press on Wi-Fi: its own panel, grown out of the button ─────
    WifiPanel {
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
        id: btPanel
        toX: sheet.x
        toW: panel.cardWidth
        toY: sheet.y
        tileW: panel.tileW
        tileH: panel.tileH
    }
    // ── and on Tailscale ────────────────────────────────────────────────
    TailscalePanel {
        id: tsPanel
        toX: sheet.x
        toW: panel.cardWidth
        toY: sheet.y
        tileW: panel.tileW
        tileH: panel.tileH
    }
    // ── a tap on Hyprland: its options ──────────────────────────────────
    HyprMenu {
        id: hyprPanel
        toX: sheet.x
        toW: panel.cardWidth
        toY: sheet.y
        tileW: panel.tileW
        tileH: panel.tileH
    }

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

    // ── Power buttons ───────────────────────────────────────────────────
    property string confirmKey: ""
    Timer { id: disarm; interval: 3000; onTriggered: panel.confirmKey = "" }
    function power(key) {
        if (key === "lock") { close(); Status.lock(); return }
        if (confirmKey !== key) { confirmKey = key; disarm.restart(); return }
        close()
        if (key === "reboot") Status.reboot()
        else Status.poweroff()
    }
}
