// Quick settings, in two stages, pulled down from the right part of the
// status bar (right of the island).
//
//   stage 1 (progress 1): just below the bar (which stays), two rows of
//     buttons:  USB · Wi‑Fi · Datos · Tailscale
//               Linterna · Bluetooth · Traductor · Rotación
//   stage 2 (progress 2): keep pulling and the card grows; the bar fades
//     and its clock flies into a big clock with the date below; then the
//     brightness and volume sliders (side to side), the eight buttons,
//               Alarma · Grabar · Micro · QR
//               Bloquear · Reiniciar · Apagar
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
import Qt.labs.folderlistmodel

PanelWindow {
    id: panel

    property var island: null       // Island.qml (the wallpaper picker lives there)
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
    onEChanged: {
        Status.quickPanel = e      // the bar and island fade out in stage 2 only
        if (e < 0.99) gifPicking = false
    }

    SpringAnimation { id: springAnim; target: panel; property: "progress"
                      spring: 3.2; damping: 0.32; mass: 1; epsilon: 0.002 }
    NumberAnimation { id: easeAnim; target: panel; property: "progress"
                      duration: Theme.animNormal; easing.type: Easing.OutCubic }
    function goTo(t) {
        springAnim.stop(); easeAnim.stop()
        _target = t
        if (t === 0) confirmKey = ""
        // opening (into stage 1 from above, or into stage 2) bounces
        if (t === 2 || (t === 1 && progress < 1)) { springAnim.to = t; springAnim.restart() }
        else { easeAnim.to = t; easeAnim.restart() }
    }

    function refresh() {
        Status.refreshWifi(); Status.refreshBrightness(); Status.refreshRotation()
        Status.refreshUsb(); Status.refreshTailscale()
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

    // MacTahoe icons for the Wi-Fi / Datos buttons (same thresholds as
    // Status.wifiIcon / cellIcon, which the bar still uses)
    function wifiSym() {
        if (!Status.wifiPowered) return "network-wireless-disabled"
        const w = Status.wifi
        if (!w) return "nm-signal-0"
        if (w.dbm >= -55) return "nm-signal-100"
        if (w.dbm >= -67) return "nm-signal-75"
        if (w.dbm >= -75) return "nm-signal-50"
        return "nm-signal-25"
    }
    function cellSym() {
        const c = Status.cell
        if (!c || c.state === "disabled" || c.state === "failed")
            return "network-cellular-disabled"
        const q = c.quality
        if (q >= 70) return "network-cellular-signal-excellent"
        if (q >= 45) return "network-cellular-signal-good"
        if (q >= 25) return "network-cellular-signal-ok"
        if (q > 0)   return "network-cellular-signal-low"
        return "network-cellular-signal-none"
    }
    function toggle() { expanded ? close() : open() }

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
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    mask: Region { item: panel.expanded ? scrim : pullZone }

    // Right part of the status bar: pull down here to open.
    Item {
        id: pullZone
        anchors { top: parent.top; right: parent.right }
        width: parent.width - Theme.islandRight(parent.width)     // from the island on
        height: Theme.barHeight + 6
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
    // In stage 1 the bar stays sharp: blur and dim start below it, and
    // cover it too as stage 2 fades the bar out.
    Item {
        id: behind
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        height: parent.height - Theme.barHeight * (1 - panel.e)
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
            blur: Math.min(1, 0.8 * panel.p1 + 0.2 * panel.e)
        }
        Rectangle {
            anchors.fill: parent
            color: "#000000"
            opacity: 0.3 * panel.p1 + 0.2 * panel.e
        }
    }

    Rectangle {
        id: scrim
        anchors.fill: parent
        color: "transparent"    // input only: the dimming is drawn above
        TapHandler {
            enabled: panel.expanded
            onTapped: eventPoint => {
                const p = scrim.mapToItem(sheet, eventPoint.position)
                if (!sheet.contains(p)) panel.close()
            }
        }
        QuickDrag { panel: panel; enabled: panel.expanded }   // pull on anywhere, not only on the card
    }

    readonly property int cardWidth: Math.min(width - 16, 560)

    // GIF picker over the card (tap the GIF next to the big clock); closes
    // as soon as the panel leaves stage 2
    property bool gifPicking: false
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
        opacity: Math.min(1, panel.p1 / 0.4)
        scale: 0.94 + 0.06 * Math.min(1, panel.p1 / 0.4)
        transformOrigin: Item.Top

        // the panel itself: near-black like the laptop island, soft shadow
        RectangularShadow {
            anchors.fill: sheetBg
            radius: sheetBg.radius
            blur: 24
            offset: Qt.vector2d(0, 6)
            color: Theme.qsShadow
            cached: true
        }
        Rectangle {
            id: sheetBg
            anchors.fill: parent
            radius: 28
            color: Theme.qsPanel
        }

        QuickDrag { panel: panel }

        // ── GIF picker: covers the card, thumbnails of ~/Pictures/gifs ──
        Rectangle {
            id: gifPicker
            z: 10
            anchors.fill: parent
            anchors.margins: 4
            radius: 28
            color: Theme.qsPanel
            visible: opacity > 0
            opacity: panel.gifPicking ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Theme.animNormal } }

            MouseArea { anchors.fill: parent }  // keeps touches off the card below

            FolderListModel {
                id: gifFiles
                folder: "file://" + Status.gifDir
                nameFilters: ["*.gif", "*.GIF"]
                showDirs: false
                sortField: FolderListModel.Name
            }

            RowLayout {
                id: pickerHead
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 18 }
                Text {
                    Layout.fillWidth: true
                    text: "GIF junto a la hora"
                    font.family: Theme.barFont
                    font.pixelSize: 12
                    font.weight: Font.Medium
                    font.letterSpacing: 1.4
                    font.capitalization: Font.AllUppercase
                    color: Theme.qsInkVariant
                }
                Rectangle {     // close
                    implicitWidth: 36; implicitHeight: 36; radius: 18
                    color: Theme.qsButton
                    Icon { anchors.centerIn: parent; text: "close"; font.pixelSize: 20; color: Theme.qsInkVariant }
                    TapHandler { onTapped: panel.gifPicking = false }
                }
            }

            GridView {
                id: gifGrid
                anchors { left: parent.left; right: parent.right; top: pickerHead.bottom
                          bottom: parent.bottom; margins: 14; topMargin: 12 }
                clip: true
                cellWidth: Math.floor(width / 4)
                cellHeight: cellWidth
                // first cell: "Ninguno", then every GIF
                model: gifFiles.count + 1
                delegate: Item {
                    required property int index
                    readonly property string name: index === 0 ? "" : gifFiles.get(index - 1, "fileName")
                    readonly property bool chosen: name === Status.clockGif
                    width: gifGrid.cellWidth; height: gifGrid.cellHeight
                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: 5
                        radius: Theme.qsButtonRadius
                        color: parent.chosen ? Theme.qsAccentContainer : Theme.qsButton
                        border.width: parent.chosen ? 2 : 0
                        border.color: Theme.qsAccent
                        scale: cellTap.pressed ? 0.92 : 1
                        Behavior on scale { NumberAnimation { duration: Theme.animFast } }
                        Image {     // first frame only: 14 GIFs playing at once is heavy
                            visible: index > 0
                            anchors.fill: parent
                            anchors.margins: 8
                            source: index > 0 ? "file://" + Status.gifDir + "/" + parent.parent.name : ""
                            sourceSize: Qt.size(160, 160)
                            fillMode: Image.PreserveAspectFit
                            asynchronous: true
                            smooth: true
                        }
                        Text {
                            visible: index === 0
                            anchors.centerIn: parent
                            text: "Ninguno"
                            font.family: Theme.barFont
                            font.pixelSize: 12
                            color: Theme.qsInkVariant
                        }
                        TapHandler {
                            id: cellTap
                            onTapped: { Status.setClockGif(parent.parent.name); panel.gifPicking = false }
                        }
                    }
                }
            }
        }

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
                clip: true
                opacity: panel.e
                ColumnLayout {
                    id: topCol
                    width: parent.width
                    y: parent.height - implicitHeight     // revealed from its bottom up
                    spacing: 10

                    // the big clock, and the chosen GIF (~/Pictures/gifs) at the
                    // right edge, on the clock's line
                    RowLayout {
                        id: clockRow
                        Layout.fillWidth: true
                        Layout.leftMargin: 6
                        Layout.rightMargin: 10
                        spacing: 16
                        ColumnLayout {
                            id: clockCol
                            Layout.alignment: Qt.AlignVCenter
                            spacing: -2
                            Text {
                                // its place only: the flying clock (below) is drawn here
                                id: bigClock
                                text: Qt.formatDateTime(Status.now, "HH:mm")
                                font.family: Theme.barFont
                                font.pixelSize: 52
                                font.weight: Font.Light
                                color: Theme.fg
                                opacity: 0
                            }
                            Text {
                                text: Status.now.toLocaleDateString(Qt.locale("es_ES"), "dddd d 'de' MMMM")
                                font.family: Theme.barFont
                                font.pixelSize: 15
                                color: Theme.qsInkVariant
                            }
                        }
                        Item { Layout.fillWidth: true }     // pushes the GIF right
                        Item {
                            id: gifBox
                            // on the line of the time (the date is below it)
                            Layout.alignment: Qt.AlignTop
                            Layout.topMargin: 2
                            implicitWidth: 58; implicitHeight: 58
                            readonly property bool hasGif: Status.clockGif !== ""
                            AnimatedImage {
                                anchors.fill: parent
                                visible: gifBox.hasGif
                                source: gifBox.hasGif ? "file://" + Status.gifDir + "/" + Status.clockGif : ""
                                fillMode: Image.PreserveAspectFit
                                smooth: true
                                // only animates while the clock is on screen
                                playing: panel.e > 0.05 && panel.shown > 0
                            }
                            Rectangle {     // nothing chosen yet: where to tap
                                visible: !gifBox.hasGif
                                anchors.centerIn: parent
                                width: 46; height: 46; radius: 14
                                color: Theme.qsButton
                                Icon { anchors.centerIn: parent; text: "gif_box"; font.pixelSize: 22; color: Theme.qsInkVariant }
                            }
                            TapHandler { onTapped: panel.gifPicking = true }
                        }
                    }
                    SectionCard {
                        shownIn: panel.e > 0.3
                        order: 0
                        PillSlider {
                            Layout.fillWidth: true
                            stretch: panel.tileStretch / 2
                            icon: "display-brightness"
                            value: Status.brightness
                            onMoved: v => Status.setBrightness(v)
                        }
                        PillSlider {
                            Layout.fillWidth: true
                            stretch: panel.tileStretch / 2
                            icon: Status.muted || Status.volume === 0 ? "audio-volume-muted"
                                  : Status.volume < 0.34 ? "audio-volume-low"
                                  : Status.volume < 0.67 ? "audio-volume-medium" : "audio-volume-high"
                            value: Status.volume
                            fill: Status.muted ? Theme.qsInkVariant : Theme.qsAccent   // muted: grey, as on the laptop
                            onMoved: v => Status.setVolume(v)
                        }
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

                QuickTile {
                    Layout.fillWidth: true
                    stretch: panel.tileStretch
                    icon: "drive-removable-media-usb"
                    label: "USB"
                    active: Status.usbLinked
                    onTapped: if (Status.usbLinked) Status.copyUsbSsh()   // "ssh user@addr" for the laptop
                }
                QuickTile {
                    Layout.fillWidth: true
                    stretch: panel.tileStretch
                    kind: "white"
                    icon: panel.wifiSym()
                    label: Status.wifiPowered && Status.wifi
                           ? Status.wifi.ssid.replace(/\\x20/g, " ").trim() : "Wi‑Fi"
                    active: Status.wifiPowered
                    onTapped: Status.setWifi(!Status.wifiPowered)
                }
                QuickTile {
                    Layout.fillWidth: true
                    stretch: panel.tileStretch
                    kind: "white"
                    icon: panel.cellSym()
                    label: Status.cell && Status.cell.tech ? "Datos " + Status.cell.tech : "Datos"
                    active: Status.cell !== null && Status.cell.state === "connected"
                    // on/off needs a switch in nx769j-mobile-data (root): shows state only
                }
                QuickTile {
                    Layout.fillWidth: true
                    stretch: panel.tileStretch
                    kind: "vpn"
                    dots: true
                    label: "Tailscale"
                    available: Status.tailscaleInstalled
                    active: Status.tailscaleUp
                    onTapped: Status.setTailscale(!Status.tailscaleUp)
                }
                QuickTile {
                    Layout.fillWidth: true
                    stretch: panel.tileStretch
                    icon: "flashlight"
                    label: "Linterna"
                    available: false        // no torch LED exposed by the kernel yet
                }
                QuickTile {
                    Layout.fillWidth: true
                    stretch: panel.tileStretch
                    kind: "white"
                    icon: Status.btOn || Status.btDevice ? "bluetooth" : "bluetooth-disabled"
                    label: Status.btDevice ? Status.btDevice.name : "Bluetooth"
                    active: Status.btOn
                    onTapped: Status.setBluetooth(!Status.btOn)
                }
                QuickTile {
                    Layout.fillWidth: true
                    stretch: panel.tileStretch
                    icon: "preferences-desktop-locale"
                    label: "Traductor"
                    available: false        // no translator app yet
                }
                QuickTile {
                    Layout.fillWidth: true
                    stretch: panel.tileStretch
                    icon: Status.rotationLocked ? "budgie-rotation-lock-button" : "budgie-rotation-button"
                    label: "Rotación"
                    active: !Status.rotationLocked
                    onTapped: Status.setRotationLocked(!Status.rotationLocked)
                }
              }
            }

            // ── Stage 2, below the buttons: more, and the power buttons ─
            Item {
                id: sectBottom
                Layout.fillWidth: true
                Layout.preferredHeight: bottomCol.implicitHeight * panel.e
                clip: true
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
                        columns: 4
                        columnSpacing: 10
                        rowSpacing: 10
                        uniformCellWidths: true
                        QuickTile {
                            Layout.fillWidth: true
                            stretch: panel.tileStretch
                            icon: "alarm"; label: "Alarma"
                            available: false
                        }
                        QuickTile {
                            Layout.fillWidth: true
                            stretch: panel.tileStretch
                            icon: "screencast-recorded"; label: "Grabar"
                            available: false    // no screen recorder installed yet
                        }
                        QuickTile {
                            Layout.fillWidth: true
                            stretch: panel.tileStretch
                            icon: Status.micMuted ? "audio-input-microphone-muted" : "audio-input-microphone"
                            label: "Micro"
                            available: Status.source !== null
                            active: !Status.micMuted
                            onTapped: Status.setMicMuted(!Status.micMuted)
                        }
                        QuickTile {
                            Layout.fillWidth: true
                            stretch: panel.tileStretch
                            icon: "qrscanner"; label: "QR"
                            available: false
                        }
                        QuickTile {
                            Layout.fillWidth: true
                            stretch: panel.tileStretch
                            icon: "image-x-generic"; label: "Fondo"
                            // the wallpaper picker lives in the island
                            onTapped: { panel.close(); if (panel.island) panel.island.openWallpapers() }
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
                                { key: "lock",   icon: "system-lock-screen", label: "Bloquear" },
                                { key: "reboot", icon: "system-reboot",      label: "Reiniciar" },
                                { key: "off",    icon: "system-shutdown",    label: "Apagar" },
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
    readonly property real clockT: e * e * (3 - 2 * e)   // smoothstep
    readonly property real bigRatio: 52 / Theme.barFontSize
    Item {
        visible: panel.e > 0
        x: panel.fromX + (panel.toX - panel.fromX) * panel.clockT
        y: panel.fromY + (panel.toY - panel.fromY) * panel.clockT
        Text {
            id: smallClock
            text: Qt.formatDateTime(Status.now, "HH:mm")
            font.family: Theme.barFont      // as in the bar
            font.pixelSize: Theme.barFontSize
            font.weight: Font.DemiBold
            color: Theme.fg
            transformOrigin: Item.TopLeft
            scale: 1 + (panel.bigRatio - 1) * panel.clockT
            opacity: 1 - panel.clockT
        }
        Text {
            text: Qt.formatDateTime(Status.now, "HH:mm")
            font.family: Theme.barFont
            font.pixelSize: 52
            font.weight: Font.Light
            color: Theme.fg
            transformOrigin: Item.TopLeft
            scale: 1 / panel.bigRatio + (1 - 1 / panel.bigRatio) * panel.clockT
            opacity: panel.clockT
        }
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
