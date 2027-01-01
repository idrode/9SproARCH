// Quick settings of the three themes: the same panels and movements, black
// cards (mint in "tarjeta"; pale cyan, orange and white in "negro") or white
// ones with thick lines and hard shadows on cyan. Pulled down from the top:
//   · a card with the clock, the date under it and, on its last line, the
//     brightness slider
//   · under it a plate from side to side: USB · Wi‑Fi · Datos · Tailscale
//     (a tap on Wi‑Fi or Tailscale opens its panel, a long press turns it
//     on or off)
//   · at the bottom of the screen the usual row (fastfetch, profile,
//     Hyprland, power), with square corners
import Quickshell
import Quickshell.Wayland
import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import QtQuick.Shapes

PanelWindow {
    id: panel

    property bool off: true         // another theme's panel is in use (shell.qml)
    onOffChanged: if (off) { dragging = false; goTo(0) }

    // 0 hidden, 1 open; past 1 it stretches a little.
    property real progress: 0
    property bool dragging: false
    readonly property bool expanded: progress > 0
    readonly property real shown: snapReady || snapGaveUp ? progress : 0
    readonly property real p1: Math.min(1, shown)
    readonly property real stretch: Math.max(0, shown - 1) * 220     // px, past the end and in the bounce
    onP1Changed: if (!off || expanded) Status.quickPanel = solo !== "" ? 0 : p1    // the bar fades out

    SpringAnimation { id: springAnim; target: panel; property: "progress"
                      spring: 3.2; damping: 0.32; mass: 1; epsilon: 0.002 }
    NumberAnimation { id: easeAnim; target: panel; property: "progress"
                      duration: Theme.animNormal; easing.type: Easing.OutCubic }
    SequentialAnimation {
        id: arrive
        NumberAnimation { target: panel; property: "progress"; to: 1.18
                          duration: 240; easing.type: Easing.OutCubic }
        NumberAnimation { target: panel; property: "progress"; to: 1
                          duration: 520; easing.type: Easing.OutElastic; easing.amplitude: 1; easing.period: 0.5 }
    }
    NumberAnimation { id: settle; target: panel; property: "progress"; to: 1
                      duration: 520; easing.type: Easing.OutElastic; easing.amplitude: 1; easing.period: 0.5 }
    function goTo(t) {
        springAnim.stop(); easeAnim.stop()
        arrive.stop(); settle.stop()
        // 0 closed, 1 the two cards, 2 with the rest of the buttons
        goMore(t === 2 ? 1 : 0)
        t = Math.min(t, 1)
        if (t === 0) focusCard = null
        if (t === 0) tileCancel()
        if (t === 0) { soundPanel.dismiss(); powerMenu.dismiss(); fetchPanel.dismiss(); profilePanel.dismiss(); wifiPanel.dismiss(); tsPanel.dismiss(); btPanel.dismiss(); torchFader.dismiss(); hyprPanel.dismiss() }
        if (t === 1 && progress < 0.999) arrive.restart()
        else if (t === 1) settle.restart()
        else { easeAnim.to = t; easeAnim.restart() }
    }

    function refresh() {
        Status.refreshWifi(); Status.refreshBrightness()
        Status.refreshUsb(); Status.refreshTailscale(); Status.refreshData()
        fetchPanel.refresh()
        wifiPanel.refresh()      // the list is there before it unrolls
        tsPanel.refresh()
        Status.refreshRotation(); Torch.refresh(); Tor.refresh()
    }
    function opening() {
        if (progress !== 0) return
        refresh()
        snapGaveUp = false
        snapWait.restart()
        snapLoader.active = false
        snapLoader.active = true
    }
    property bool snapGaveUp: false
    Timer { id: snapWait; interval: 200; onTriggered: panel.snapGaveUp = true }
    function open()     { opening(); goTo(1) }
    function openFull() { opening(); goTo(2) }
    function close() {
        if (solo === "") { goTo(0); return }
        for (const p of [wifiPanel, btPanel, tsPanel, hyprPanel, powerMenu, profilePanel]) if (p.isOpen) p.close()
    }

    // ── One panel alone, from a button of the bar of "noctara" (SideBar.qml) ──
    // Only that panel, beside the bar: no clock, buttons nor blur behind.
    // The bar stays in reach: another button changes to its panel, the same
    // one closes it. `spot` is the button, in screen coordinates.
    property string solo: ""
    readonly property real soloX: Theme.sideW + 8
    readonly property real soloY: Theme.barHeight + 8
    readonly property real subX: solo !== "" ? soloX : sheet.x
    readonly property real subW: solo !== "" ? width - soloX - 8 : cardWidth
    function openAlone(what, spot, page) {
        const all = { wifi: wifiPanel, bluetooth: btPanel, tailscale: tsPanel, settings: hyprPanel, power: powerMenu }
        const key = what + (page || "")
        if (solo === key && soloOpen) { close(); return }
        if (solo === "" && progress > 0) return        // the whole panel is there
        springAnim.stop(); easeAnim.stop(); arrive.stop(); settle.stop(); moreAnim.stop()
        // the edge of the bar, beside or under the icon
        soloSpot.x = Theme.sideW; soloSpot.y = spot.y
        soloSpot.width = 1; soloSpot.height = spot.height
        const before = solo
        solo = key
        if (before === "") { refresh(); snapGaveUp = true; more = 0; progress = 1 }
        const next = all[what]
        soloChanging = true      // between one and the next nothing is shown: not the end of it
        for (const p of [wifiPanel, btPanel, tsPanel, hyprPanel, powerMenu, profilePanel]) if (p.shown) p.dismiss()
        if (what === "power") powerMenu.open()
        else next.openFrom(soloSpot)
        if (what === "settings") hyprPanel.showPage(page || "home")
        soloChanging = false
    }
    // the top of a panel h tall: its lower side level with its icon's, where it fits
    function soloTop(h) {
        return Math.max(soloY, Math.min(height - Theme.navHeight - 10, soloSpot.y + soloSpot.height) - h)
    }
    readonly property bool soloOpen: wifiPanel.isOpen || btPanel.isOpen || tsPanel.isOpen || hyprPanel.isOpen || powerMenu.isOpen || profilePanel.isOpen
    property bool soloChanging: false
    onSubShownChanged: if (!subShown && !soloOpen && !soloChanging && solo !== "") { progress = 0; solo = "" }
    Item { id: soloSpot; readonly property real radius: 0; readonly property color bg: Theme.sSurface }
    Item {      // what takes the finger then: all but the bar
        id: soloZone
        x: Theme.sideW; y: panel.soloY - 8
        width: panel.width - x; height: panel.height - y
        Rectangle { anchors.fill: parent; color: "#000000"; visible: panel.solo !== ""
                    opacity: 0.45 * Math.max(panel.subE, powerMenu.e) }
    }
    function toggle()   { expanded ? close() : open() }
    function openSound() { open(); soundLater.restart() }
    function openPower() { if (progress < 0.5) open(); powerLater.restart() }
    Timer { id: powerLater; interval: 900; onTriggered: powerMenu.open() }
    Timer { id: soundLater; interval: 600; onTriggered: soundPanel.open() }
    // the faders first fold back, so the button is where it will return to
    function showWifi() {
        if (soundPanel.e > 0) { soundPanel.close(); wifiLater.restart() }
        else wifiPanel.openFrom(wifiButton)
    }
    function openWifi() { open(); wifiLater.restart() }
    Timer { id: wifiLater; interval: 450; onTriggered: panel.showWifi() }
    property Item wifiButton: null    // wherever the user has put them
    property Item tsButton: null
    property Item btButton: null      // in the second stage, once loaded
    function showBluetooth(tile) {
        if (soundPanel.e > 0) { soundPanel.close(); btButton = tile; btLater.restart() }
        else btPanel.openFrom(tile)
    }
    function openBluetooth() { openFull(); btLater.restart() }
    Timer { id: btLater; interval: 450; onTriggered: if (panel.btButton) panel.showBluetooth(panel.btButton) }
    function showTailscale() {
        if (soundPanel.e > 0) { soundPanel.close(); tsLater.restart() }
        else tsPanel.openFrom(tsButton)
    }
    function openTailscale() { open(); tsLater.restart() }
    Timer { id: tsLater; interval: 450; onTriggered: panel.showTailscale() }
    property Item leftArrow: null       // the clock card.s: the settings grow from it
    function showHypr() { soundPanel.close(); hyprPanel.openFrom(leftArrow) }
    property string setPage: "home"
    function openSettings(page = "home") { setPage = page; open(); hyprLater.restart() }
    Timer { id: hyprLater; interval: 600; onTriggered: { hyprPanel.openFrom(panel.leftArrow)
                                                         hyprPanel.showPage(panel.setPage) } }

    readonly property bool subShown: btPanel.shown || torchFader.shown || wifiPanel.shown || tsPanel.shown || hyprPanel.shown || powerMenu.shown || fetchPanel.shown || profilePanel.shown
    readonly property real subE: Math.max(wifiPanel.e, tsPanel.e, btPanel.e, hyprPanel.e)
    readonly property int square: low ? 104 : 150          // the clock over the Wi-Fi panel
    readonly property real drop: Math.max(wifiPanel.t, tsPanel.t, btPanel.t, hyprPanel.t)     // the clock makes way for a panel
    readonly property real narrow: Math.max(soundPanel.e, Math.min(1, drop))

    function back() {
        if (soundPanel.isOpen) soundPanel.close()
        else if (powerMenu.isOpen) powerMenu.close()
        else if (fetchPanel.isOpen) fetchPanel.close()
        else if (profilePanel.isOpen) profilePanel.back()
        else if (wifiPanel.isOpen) wifiPanel.close()
        else if (tsPanel.isOpen) tsPanel.close()
        else if (btPanel.isOpen) btPanel.close()
        else if (hyprPanel.isOpen) hyprPanel.back()      // under them: they open from it too
        else close()
    }

    readonly property bool snapReady: snapLoader.item ? snapLoader.item.hasContent : false
    onProgressChanged: if (progress === 0 && !dragging) snapLoader.active = false

    // ── Dragging: finger px <-> stage ───────────────────────────────────
    // _d1 px open the two cards, _d2 more bring the rest of the buttons;
    // past that, the rubber band (progress over 1: the cards stretch).
    property real more: 0           // the second stage, 0..1
    NumberAnimation { id: moreAnim; target: panel; property: "more"
                      duration: 420; easing.overshoot: 1.4 }
    function goMore(t) {
        moreAnim.stop()
        if (more === t) return
        moreAnim.to = t
        moreAnim.easing.type = t > more ? Easing.OutBack : Easing.OutCubic
        moreAnim.start()
    }
    property real _d1: 1
    property real _d2: 1
    property real _fromPx: 0
    property real _lastDy: 0
    function dragStart() {
        springAnim.stop(); easeAnim.stop(); arrive.stop(); settle.stop(); moreAnim.stop(); opening()
        _d1 = Math.min(420, (height > 100 ? height : screen.height) * 0.6)     // no size yet while unmapped
        _d2 = Math.max(120, moreGrid.implicitHeight + 40)
        _fromPx = Math.min(1, progress) * _d1 + Math.max(0, Math.min(1, more)) * _d2
        dragging = true
    }
    function dragMove(dy) {
        _lastDy = dy
        const px = Math.max(0, _fromPx + dy)
        const over = (px - _d1 - _d2) / _d1
        more = Math.max(0, Math.min(1, (px - _d1) / _d2))
        progress = over > 0 ? 1 + 0.22 * (1 - 1 / (1 + 3 * over)) : Math.min(1, px / _d1)
    }
    function dragEnd() {
        if (!dragging) return
        dragging = false
        if (progress < 1 && more === 0) goTo(_lastDy > 0 ? (progress > 0.25 ? 1 : 0) : (progress < 0.75 ? 0 : 1))
        else goTo(_lastDy > 0 ? (more > 0.25 ? 2 : 1) : (more < 0.75 ? 1 : 2))
    }

    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    readonly property bool typing: wifiPanel.typing || btPanel.typing || profilePanel.typing
    WlrLayershell.layer: typing ? WlrLayer.Top : WlrLayer.Overlay
    WlrLayershell.namespace: "nx769j-quick-settings"
    TouchLog { name: "nx769j-quick-settings" }
    WlrLayershell.keyboardFocus: typing ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
    mask: Region { item: panel.solo !== "" ? soloZone : panel.expanded ? scrim : null }
    // No window while closed: its buffers are some 60 MB. It stays a little
    // after closing, so opening it again is at once. The bar's pull zone, which
    // must always be there, is in Gestures.qml.
    visible: expanded || dragging || snapLoader.active || linger.running
    onExpandedChanged: if (expanded) linger.stop(); else linger.restart()
    onDraggingChanged: if (!dragging && progress === 0) snapLoader.active = false      // a pull that went nowhere
    Timer { id: linger; interval: 10000 }

    Loader {
        id: snapLoader
        anchors.fill: parent
        active: false
        sourceComponent: ScreencopyView {
            captureSource: panel.screen
            live: false
            visible: false
        }
    }
    Item {
        id: behind
        visible: panel.solo === ""
        z: Theme.neo ? -2 : 0         // neo: the focus is a shadow, under the cards
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        height: parent.height - Theme.barHeight * (1 - panel.p1)
        clip: true
        MultiEffect {
            x: 0; y: behind.height - panel.height
            width: panel.width; height: panel.height
            source: snapLoader.item
            visible: panel.snapReady && panel.shown > 0
            autoPaddingEnabled: false
            blurEnabled: true
            blurMax: 64
            blurMultiplier: 0.6
            blur: panel.p1
            saturation: Theme.veilFade * panel.p1
        }
        Rectangle { anchors.fill: parent; color: Theme.pick("#000000", Theme.white); opacity: Theme.pick(0.5, Theme.veil) * panel.p1 }
    }

    Rectangle {
        id: scrim
        z: Theme.neo ? -2 : 0
        anchors.fill: parent
        color: "transparent"
        TapHandler {
            enabled: panel.expanded && !panel.subShown
            onTapped: eventPoint => {
                const p = scrim.mapToItem(sheet, eventPoint.position)
                const q = scrim.mapToItem(lastRow, eventPoint.position)
                if (!sheet.contains(p) && !lastRow.childAt(q.x, q.y)) panel.close()
            }
        }
        QuickDrag { panel: panel; enabled: panel.expanded && panel.dragId === "" && !panel.subShown }
    }

    // the apps with a window, in the order they were opened
    readonly property int cardWidth: Math.min(width - Theme.pick(16, 32), 560)      // neo: room for the shadows
    readonly property int gap: 14       // between cards
    // a tap on a button of the last row while the panel of another is open
    // goes straight to its own (on the open one.s button, it closes it)
    function rowTap(x, y) {
        const row = [[fetchBar, fetchPanel], [photoButton, profilePanel], [powerButton, powerMenu]]
        const hit = row.find(r => r[0].contains(r[0].mapFromItem(null, x, y)))
        if (!hit) return false
        const open = !hit[1].isOpen
        for (const r of row) if (r[1].isOpen) r[1].close()
        if (open) hit[1].open()
        return true
    }
    property Item focusCard: null     // the last card touched
    // the sheet.s top when its cards are h tall
    function restY(h) {
        return Math.max(Theme.barHeight + 4, Math.min((height - h + cards.stretched) / 2 - 90, lastRow.height > 0 ? height - Theme.navHeight - 14 - lastRow.height - 8 - h : height))
    }
    // where the focus ring goes: the final place of what opens or folds back
    // (the panels unroll on their own), the live one of the other cards
    function focusRect(it) {
        if (it.goal !== undefined) return it.goal
        const closedH = cards.implicitHeight - (soundRow.height - soundRow.rest)
        if (it === soundPanel) {
            const h = low ? Math.max(soundRow.rest, 210) : soundRow.side
            return Qt.rect(sheet.x + cardWidth - soundRow.side, restY(closedH - soundRow.rest + h), soundRow.side, h)
        }
        if (it === clockCard) return Qt.rect(sheet.x, restY(closedH), cardWidth, soundRow.rest)
        let px = 0, py = 0
        for (let p = it; p; p = p.parent) { px += p.x; py += p.y }
        return Qt.rect(px, py, it.width, it.height)
    }
    // an open panel has the focus; if not, the last card touched
    readonly property Item focused: powerMenu.isOpen ? powerMenu
        : wifiPanel.isOpen ? wifiPanel
        : tsPanel.isOpen ? tsPanel
        : btPanel.isOpen ? btPanel
        : fetchPanel.isOpen ? fetchPanel
        : profilePanel.isOpen ? profilePanel
        : hyprPanel.isOpen ? hyprPanel
        : soundPanel.isOpen ? soundPanel
        : focusCard && focusCard.visible ? focusCard : clockCard
    readonly property bool low: height < 700       // on its side
    readonly property int corner: Theme.r(30)
    readonly property real tileW: (cardWidth - 28 - 30) / 4
    readonly property real tileRatio: low ? 0.5 : 0.62

    Binding { target: Theme; property: "cardOpen"; value: panel.shown > 0 }
    Rectangle {       // the wallpaper behind, dimmed for contrast
        z: Theme.neo ? -2 : 0
        anchors.fill: parent
        color: Theme.pick("#101012", "transparent")
        opacity: panel.shown > 0 ? 0.18 * panel.p1 : 0
        visible: opacity > 0 && panel.solo === ""
    }
    // ── The cards: down from above, as in the other themes, to their place ───────────────────────────────────────────────────
    Item {
        id: sheet
        anchors.horizontalCenter: parent.horizontalCenter
        width: panel.cardWidth
        height: cards.implicitHeight
        // a bit above the middle; on its side, never over the last row
        readonly property real midY: panel.restY(height)
        // a panel of the last row that needs the room pushes the cards up
        readonly property real bottomAt: midY + height
        readonly property real push: [fetchPanel, profilePanel, powerMenu].reduce((n, g) =>
            g.shown ? Math.max(n, bottomAt + panel.gap * Math.min(1, g.e) - g.boxY) : n, 0)
        readonly property real yOpen: midY + (Theme.barHeight + 4 - midY) * panel.drop - push * (1 - Math.min(1, panel.drop))
        // past 1 the spring pushes it a little further down and back
        y: yOpen - (1 - panel.p1) * (height + yOpen + 8) + Math.max(0, panel.shown - 1) * 70
        visible: panel.shown > 0 && panel.solo === ""
        opacity: Math.min(1, panel.p1 / 0.4) * (panel.low ? 1 - hyprPanel.e : 1)     // the settings go over it
        scale: 0.94 + 0.06 * Math.min(1, panel.p1 / 0.4)
        transformOrigin: Item.Top

        QuickDrag { panel: panel; enabled: !panel.subShown }

        Column {
            id: cards
            // what the stretch adds: it grows downwards, the top stays put
            readonly property real stretched: panel.stretch * 0.75
            width: parent.width
            spacing: panel.gap

            // clock and date; the card's bottom edge is the brightness fader.
            // For the sound, it narrows to the left and the faders take over
            Item {
            id: soundRow
            width: parent.width
            readonly property real side: Math.round(width * 0.72)
            readonly property real rest: clockCol.implicitHeight + (panel.low ? 36 : 72) + panel.stretch / 2
            height: rest + ((panel.low ? Math.max(rest, 210) : side) - rest) * soundPanel.t
            Rectangle {
                id: clockCard
                GlassEdge {}
                HardShadow { off: 6 }
                FocusFrame { onTouched: panel.focusCard = clockCard }
                width: soundRow.width - (soundRow.side + panel.gap) * soundPanel.t - (soundRow.width - panel.square) * panel.drop
                x: (soundRow.width - width) / 2 * panel.drop
                // narrow, it is also lower, level with the middle of the faders
                height: soundRow.rest + ((panel.low ? 170 : 188) - soundRow.rest) * soundPanel.t + (panel.square - soundRow.rest) * panel.drop
                y: (soundRow.height - height) / 2 * (1 - panel.drop)
                radius: panel.corner
                color: Theme.hue(Theme.slab, Theme.pick("#e6000000", Theme.white))


                // the card.s edge
                Rectangle {
                    anchors.fill: parent
                    radius: parent.radius
                    color: "transparent"
                    border { width: Theme.hue(1, Theme.line(0)); color: Theme.hue(Theme.hair, Theme.ink) }
                }
                ColumnLayout {
                    id: clockCol
                    anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; }
                    spacing: 0
                    opacity: Math.max(0, 1 - panel.narrow * 2)
                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: Theme.thin ? Qt.formatDateTime(Status.now, "HH") + "<font color=\"" + Theme.orange + "\">:</font>" + Qt.formatDateTime(Status.now, "mm")
                                          : Qt.formatDateTime(Status.now, "HH:mm")
                        textFormat: Theme.thin ? Text.StyledText : Text.PlainText
                        font.family: Theme.textFont
                        font.weight: Theme.pad ? Font.DemiBold : Theme.hue(Font.Thin, Theme.pick(Font.Medium, Font.Bold))
                        font.pixelSize: panel.low ? 72 : 112
                        color: Theme.qsInk
                    }
                    BrightnessRule {
                        visible: Theme.name === "negro" && !panel.low
                        Layout.alignment: Qt.AlignHCenter
                        Layout.bottomMargin: 14
                    }
                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: Status.now.toLocaleDateString(Qt.locale("es_ES"), "dddd d 'de' MMMM")
                        font.family: Theme.textFont
                        font.weight: Theme.pick(Font.Medium, Font.Bold)
                        font.pixelSize: Theme.thin ? 12 : Theme.pad ? 17 : 15
                        font.capitalization: Theme.thin ? Font.AllUppercase : Font.MixedCase
                        font.letterSpacing: Theme.thin ? 3 : 0
                        color: Theme.pad ? "#b8ffffff" : Theme.hue(Theme.sky, Theme.qsInk)
                    }
                }
                // narrow: the hour over the minutes
                Column {
                    anchors.centerIn: parent
                    anchors.horizontalCenterOffset: -8 * soundPanel.e
                    opacity: Math.max(0, panel.narrow * 2 - 1)
                    visible: opacity > 0
                    spacing: -18
                    Repeater {
                        model: ["HH", "mm"]
                        Text {
                            required property string modelData
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: Qt.formatDateTime(Status.now, modelData)
                            font.family: Theme.textFont
                            font.weight: Theme.pad ? Font.DemiBold : Theme.hue(Font.Thin, Theme.pick(Font.Medium, Font.Bold))
                            font.pixelSize: panel.low ? 52 : 60
                            color: modelData === "mm" ? Theme.hue(Theme.sky, Theme.qsInk) : Theme.qsInk
                        }
                    }
                }
                // a triangle at each side; the right one opens the sound panel
                Repeater {
                    model: [-1, 1]
                    Item {
                        id: arrow
                        required property int modelData
                        readonly property color bg: Theme.qsMint
                        readonly property real radius: 5
                        Component.onCompleted: if (modelData < 0) panel.leftArrow = arrow
                        width: 52; height: 72
                        x: modelData < 0 ? 6 : clockCard.width - width - 6 + 14 * soundPanel.e
                        y: (clockCard.height - height) / 2 - 6
                        visible: opacity > 0
                        opacity: (modelData < 0 ? 1 - soundPanel.e : 1) * (1 - panel.drop) * (arrowTap.pressed ? 0.5 : 1)
                        Shape {
                            anchors.centerIn: parent
                            width: 16; height: 26
                            preferredRendererType: Shape.CurveRenderer
                            // open, the right one points back
                            rotation: arrow.modelData < 0 ? 180 : 180 * soundPanel.e
                            ShapePath {
                                strokeWidth: Theme.pad ? 2.5 : Theme.hue(1.75, Theme.pick(3, 5)); capStyle: Theme.pick(ShapePath.RoundCap, ShapePath.SquareCap); joinStyle: Theme.pick(ShapePath.RoundJoin, ShapePath.MiterJoin)
                                strokeColor: Theme.pad ? "#8cffffff" : Theme.hue(Theme.orange, Theme.pick("#b3ffffff", Theme.ink))
                                fillColor: "transparent"
                                startX: 3; startY: 3
                                PathLine { x: 13; y: 13 }
                                PathLine { x: 3; y: 23 }
                            }
                        }
                        TapHandler {
                            id: arrowTap
                            enabled: !panel.subShown
                            onTapped: arrow.modelData > 0 ? soundPanel.toggle() : panel.showHypr()
                        }
                    }
                }
                // brightness, with nothing drawn: a sideways slide along the
                // lower side of the card; a tap does nothing
                MouseArea {
                    id: fader
                    anchors { left: parent.left; right: parent.right; bottom: parent.bottom; bottomMargin: -6 }
                    height: 52
                    preventStealing: true
                    property real x0: 0
                    property real b0: 0
                    property bool sliding: false
                    onPressed: m => { x0 = m.x; b0 = Status.brightness; sliding = false }
                    onPositionChanged: m => {
                        if (!pressed) return
                        if (!sliding) {
                            if (Math.abs(m.x - x0) < 10) return
                            sliding = true
                            x0 = m.x
                        }
                        Status.setBrightness(Math.max(0, Math.min(1, b0 + (m.x - x0) / (width - 28))))
                    }
                }
            }
            // the sound faders, in the room the clock gives up
            SoundPanel {
                id: soundPanel
                x: clockCard.width + panel.gap * e
                width: Math.max(0, soundRow.width - x)
                height: parent.height
                side: soundRow.side
                corner: panel.corner
            }
            }


            // the main buttons
            Rectangle {
                id: mainCard
                GlassEdge {}
                HardShadow { off: 6 }
                FocusFrame { onTouched: panel.focusCard = mainCard }
                z: panel.dragFrom >= panel.mainCount ? 1 : 0     // a button shifting across stays on top
                width: parent.width
                height: row.implicitHeight + 28
                opacity: 1 - Math.min(1, panel.drop * 1.6)
                radius: panel.corner
                color: Theme.hue(Theme.slab, Theme.pick("#e6000000", Theme.white))
                border { width: Theme.hue(1, Theme.line(0)); color: Theme.hue(Theme.hair, Theme.ink) }
                RowLayout {
                    id: row
                    anchors { fill: parent; margins: 14 }
                    spacing: 10
                    uniformCellSizes: true
                    // the first four of the user's order (QuickOrder.qml)
                    Repeater {
                        id: mainSlots
                        model: panel.mainCount
                        QuickSlot { qp: panel }
                    }
                }
            }
            // the second stage: the rest of the buttons, in the user's order
            // (the one of the other themes, QuickOrder.qml)
            Rectangle {
                id: moreCard
                GlassEdge {}
                HardShadow { off: 6 }
                FocusFrame { onTouched: panel.focusCard = moreCard }
                z: panel.dragFrom >= 0 && panel.dragFrom < panel.mainCount ? 1 : 0
                width: parent.width
                height: Math.max(0, (moreGrid.implicitHeight + 28) * panel.more)
                visible: panel.more > 0.001
                opacity: Math.min(1, panel.more * 1.5) * (1 - Math.min(1, panel.drop * 1.6))
                radius: panel.corner
                color: Theme.hue(Theme.slab, Theme.pick("#e6000000", Theme.white))
                border { width: Theme.hue(1, Theme.line(0)); color: Theme.hue(Theme.hair, Theme.ink) }
                clip: panel.more < 0.999 && !panel.dragOn
                GridLayout {
                    id: moreGrid
                    x: 14; y: 14
                    width: parent.width - 28
                    columns: panel.low ? 5 : 4
                    columnSpacing: 10
                    rowSpacing: 10
                    uniformCellWidths: true
                    Repeater {
                        id: moreSlots
                        model: QuickOrder.ids.length - panel.mainCount
                        QuickSlot { qp: panel; first: panel.mainCount }
                    }
                }
            }
        }

    }

    // ── Moving the buttons (as in QuickPanel.qml) ───────────────────────
    // A long press lifts a button; dragged, the others make room, also from
    // one card to the other, and a copy follows the finger (ghost). The order
    // changes when it is let go: until then the pressed button must live
    readonly property int mainCount: 4
    property string dragId: ""          // the lifted button
    property int dragFrom: -1
    property int dragTo: -1
    property bool dragOn: false         // it has moved: places show the result
    property bool dragSlide: false      // the others slide to their places
    property point dragAt               // the ghost's centre
    property var dragPlaces: []         // centres of the places in sight, by index
    property size dragSize

    function slot(i) { return i < mainCount ? mainSlots.itemAt(i) : moreSlots.itemAt(i - mainCount) }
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
    function tileBegin(id, p) {
        dropAnim.stop(); dropped()
        dragId = id
        dragFrom = dragTo = QuickOrder.ids.indexOf(id)
        dragAt = p
        const held = slot(dragFrom)
        dragSize = Qt.size(held.width, held.height)
        const all = more > 0.5       // the first stage shows only its own four
        dragPlaces = QuickOrder.ids.map((_, i) => {
            if (!all && i >= mainCount) return null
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

    // ── The buttons of the second stage (as in QuickPanel.qml) ──────────
    QtObject {
        id: tiles
        property Component usb: Component {
            QuickTile {
                ratio: panel.tileRatio
                stretch: panel.stretch / 4
                radius: Theme.r(Theme.hue(on && Theme.side ? 16 : height / 2, 24))
                iconSize: 32
                icon: "usb-bold"
                label: "USB"; line: "usb"
                active: Status.usbLinked
                onTapped: if (Status.usbLinked) Status.copyUsbSsh()
            }
        }
        property Component wifi: Component {
            QuickTile {
                id: wifiTile
                onMovableChanged: if (movable) panel.wifiButton = wifiTile
                ratio: panel.tileRatio
                stretch: panel.stretch / 4
                radius: Theme.r(Theme.hue(on && Theme.side ? 16 : height / 2, 24))
                iconSize: 32
                kind: "white"
                glyph: Component {
                    WifiIcon {
                        thin: Theme.thin
                        implicitWidth: 40; implicitHeight: 40
                        powered: Status.wifiPowered
                        bars: Status.wifiBars()
                        color: wifiTile.ink
                    }
                }
                label: "Wi‑Fi"
                active: Status.wifiPowered
                onTapped: Status.setWifi(!Status.wifiPowered)
                holdable: true
                onHeld: panel.showWifi()
            }
        }
        property Component cell: Component {
            QuickTile {
                id: cellTile
                ratio: panel.tileRatio
                stretch: panel.stretch / 4
                radius: Theme.r(Theme.hue(on && Theme.side ? 16 : height / 2, 24))
                iconSize: 32
                kind: "white"
                glyph: Component {
                    CellIcon {
                        thin: Theme.thin
                        implicitWidth: 40; implicitHeight: 40
                        powered: Status.cellOn
                        bars: Status.cellBars()
                        color: cellTile.ink
                    }
                }
                label: "Datos"
                active: Status.dataSwitch ? Status.dataOn
                                          : Status.cell !== null && Status.cell.state === "connected"
                onTapped: Status.setData(!Status.dataOn)
            }
        }
        property Component tailscale: Component {
            QuickTile {
                id: tsTile
                onMovableChanged: if (movable) panel.tsButton = tsTile
                ratio: panel.tileRatio
                stretch: panel.stretch / 4
                radius: Theme.r(Theme.hue(on && Theme.side ? 16 : height / 2, 24))
                iconSize: 32
                kind: "vpn"
                glyph: Component {
                    TailscaleIcon {
                        dot: 9; gap: 5
                        connecting: Status.tailscaleConnecting
                        color: tsTile.ink
                    }
                }
                label: "Tailscale"
                available: Status.tailscaleInstalled
                active: Status.tailscaleUp || Status.tailscaleConnecting
                onTapped: Status.setTailscale(!Status.tailscaleUp)
                holdable: true
                onHeld: panel.showTailscale()
            }
        }
        property Component torch: Component {
            QuickTile { ratio: panel.tileRatio; radius: Theme.r(Theme.hue(on && Theme.side ? 16 : height / 2, 24)); iconSize: 32; stretch: panel.stretch / 8
                id: torchTile
                icon: "flashlight-bold"; label: "Linterna"; line: "flashlight_on"
                available: Torch.available
                active: Torch.on
                onTapped: Torch.set(!Torch.on)
                fader: true                 // TorchFader.qml
                opacity: torchFader.shown ? 0 : available ? 1 : 0.4
                onFaderBegin: p => torchFader.begin(torchTile, p)
                onFaderMove: p => torchFader.move(p)
                onFaderEnd: cancelled => cancelled ? torchFader.cancel() : torchFader.end()
            }
        }
        property Component bt: Component {
            QuickTile { ratio: panel.tileRatio; radius: Theme.r(Theme.hue(on && Theme.side ? 16 : height / 2, 24)); iconSize: 32; stretch: panel.stretch / 8
                id: btTile
                kind: "white"
                glyph: Component { BtIcon { thin: Theme.thin; implicitWidth: 40; implicitHeight: 40; powered: Status.btOn; color: btTile.ink } }
                label: "Bluetooth"
                active: Status.btOn
                onTapped: Status.setBluetooth(!Status.btOn)
                holdable: true
                onHeld: panel.showBluetooth(btTile)
                onMovableChanged: if (movable) panel.btButton = btTile
            }
        }
        property Component translate: Component { QuickTile { ratio: panel.tileRatio; radius: Theme.r(Theme.hue(on && Theme.side ? 16 : height / 2, 24)); iconSize: 32; stretch: panel.stretch / 8; icon: "translate-bold"; label: "Traductor"; line: "translate"
                onTapped: { panel.close(); Translator.screen() }          // the screen, translated in its place
                holdable: true
                onHeld: { panel.close(); Translator.openApp("") } } }
        property Component rotation: Component {
            QuickTile { ratio: panel.tileRatio; radius: Theme.r(Theme.hue(on && Theme.side ? 16 : height / 2, 24)); iconSize: 32; stretch: panel.stretch / 8
                id: rotTile
                glyph: Component { RotateIcon { thin: Theme.thin; implicitWidth: 40; implicitHeight: 40; powered: !Status.rotationLocked; color: rotTile.ink } }
                label: "Rotación"
                active: !Status.rotationLocked
                onTapped: Status.setRotationLocked(!Status.rotationLocked)
            }
        }
        property Component alarm: Component { QuickTile { ratio: panel.tileRatio; radius: Theme.r(Theme.hue(on && Theme.side ? 16 : height / 2, 24)); iconSize: 32; stretch: panel.stretch / 8; icon: "alarm-bold"; label: "Alarma"; line: "alarm"; available: false } }
        property Component record: Component {
            QuickTile { ratio: panel.tileRatio; radius: Theme.r(Theme.hue(on && Theme.side ? 16 : height / 2, 24)); iconSize: 32; stretch: panel.stretch / 8
                icon: "record-bold"; label: "Grabar"; line: "radio_button_checked"
                active: Recorder.active
                onTapped: {
                    if (Recorder.active) Recorder.stop()
                    else { panel.close(); Recorder.choose() }
                }
            }
        }
        property Component mic: Component {
            QuickTile { ratio: panel.tileRatio; radius: Theme.r(Theme.hue(on && Theme.side ? 16 : height / 2, 24)); iconSize: 32; stretch: panel.stretch / 8
                id: micTile
                glyph: Component { MicIcon { thin: Theme.thin; implicitWidth: 40; implicitHeight: 40; powered: !Status.micMuted; color: micTile.ink } }
                label: "Micro"
                available: Status.source !== null
                active: !Status.micMuted
                onTapped: Status.setMicMuted(!Status.micMuted)
            }
        }
        property Component qr: Component { QuickTile { ratio: panel.tileRatio; radius: Theme.r(Theme.hue(on && Theme.side ? 16 : height / 2, 24)); iconSize: 32; stretch: panel.stretch / 8; icon: "qr-bold"; label: "QR"; line: "qr_code_2"; available: false } }
        property Component awake: Component {
            QuickTile { ratio: panel.tileRatio; radius: Theme.r(Theme.hue(on && Theme.side ? 16 : height / 2, 24)); iconSize: 32; stretch: panel.stretch / 8
                id: awakeTile
                glyph: Component { CupIcon { thin: Theme.thin; implicitWidth: 40; implicitHeight: 40; powered: KeepAwake.on; color: awakeTile.ink } }
                label: "Pantalla encendida"
                active: KeepAwake.on
                onTapped: KeepAwake.set(!KeepAwake.on)
            }
        }
        property Component charge: Component {
            QuickTile { ratio: panel.tileRatio; radius: Theme.r(Theme.hue(on && Theme.side ? 16 : height / 2, 24)); iconSize: 32; stretch: panel.stretch / 8
                id: chargeTile
                glyph: Component { BarGlyph { text: "\u{F0081}"; font.pixelSize: 40; color: chargeTile.ink } }
                label: "Carga hasta el 80 %"; line: "battery_5_bar"
                active: ChargeLimit.on
                onTapped: ChargeLimit.set(!ChargeLimit.on)
            }
        }
        property Component tor: Component {
            QuickTile { ratio: panel.tileRatio; radius: Theme.r(Theme.hue(on && Theme.side ? 16 : height / 2, 24)); iconSize: 32; stretch: panel.stretch / 8
                id: torTile
                kind: "vpn"
                glyph: Component { TorIcon { connecting: Tor.connecting; on: Tor.on; color: torTile.ink } }
                label: "Tor"
                // Android's Firefox through Tor (Tor.qml)
                available: Tor.available
                active: Tor.on || Tor.connecting
                onTapped: Tor.toggle()
            }
        }
    }

    // ── The last row, at the very bottom of the screen ──────────────────
    Item {
        id: lastRow
        x: sheet.x + 14
        width: panel.cardWidth - 28
        height: 60
        y: panel.height - Theme.navHeight - 14 - height + 30 * (1 - panel.p1)
        visible: panel.shown > 0 && panel.solo === ""
        opacity: panel.p1 * (1 - Math.min(1, panel.subE * 1.6)) * (panel.low ? 1 - panel.more : 1)
        readonly property bool ready: panel.p1 >= 0.9 && !panel.subShown
        QuickDrag { panel: panel; enabled: !panel.subShown }
        QuickRound {
            id: powerButton
            opacity: Math.max(0, 1 - powerMenu.e * 4)     // it becomes its panel
            square: true
            radius: Theme.r(Theme.hue(height / 2, 18))
            anchors.right: parent.right
            size: 60
            ready: lastRow.ready
            onTapped: powerMenu.open()
            SymIcon { anchors.centerIn: parent; name: "shutdown-bold"; line: "power_settings_new"; size: Theme.hue(30, 38); color: Theme.hue(Theme.orange, powerButton.ink) }
        }
        QuickRound {
            id: photoButton
            square: true
            radius: Theme.r(Theme.hue(height / 2, 18))
            anchors { right: powerButton.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
            size: 50
            dark: true
            opacity: Math.max(0, 1 - profilePanel.e * 4) * (1 - hyprPanel.e)
            ready: lastRow.ready
            onTapped: profilePanel.open()
            ProfilePhoto { anchors { fill: parent; margins: Theme.hue(5, 7) } radius: Theme.r(Theme.hue(height / 2, 4)) }
        }
        QuickRound {
            id: fetchBar
            square: true
            radius: Theme.r(Theme.hue(height / 2, 18))
            opacity: Math.max(0, 1 - fetchPanel.e * 4) * (1 - hyprPanel.e)
            anchors.verticalCenter: parent.verticalCenter
            size: 50
            width: photoButton.x - 12
            dark: true
            ready: lastRow.ready
            onTapped: fetchPanel.open()
            BarGlyph { x: 18; anchors.verticalCenter: parent.verticalCenter
                       text: "\u{F303}"; font.pixelSize: 23; color: Theme.hue(Theme.sky, fetchBar.ink) }
            Label { x: 54; anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - x - 44; elide: Text.ElideRight
                    text: fetchPanel.os || "Sistema"; font.pixelSize: 15; color: fetchBar.ink }
            Icon { anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                   text: "keyboard_arrow_up"; font.pixelSize: 24; color: fetchBar.ink }
        }
    }

    // the bar's icons come with the panel, just above the clock card, and go
    // back to the bar when the clock makes way for something
    BarIcons {
        id: barIcons
        visible: panel.shown > 0 && panel.solo === ""
        numberK: panel.p1
        readonly property real barX: Theme.barIconsX + Theme.barPillPad
        readonly property real barY: (Theme.barHeight + Theme.barTop - height) / 2
        readonly property real endX: sheet.x + sheet.width - 6 - width
        readonly property real endY: Math.max(barY, sheet.y - 30 - height / 2)      // pushed up, not off the screen
        readonly property real k: panel.p1 * (1 - Math.max(0, Math.min(1, panel.drop * 1.5)))
        x: barX + (endX - barX) * k
        y: barY + (endY - barY) * k
    }

    WifiPanel {
        z: 1        // over the settings, which open it too
        id: wifiPanel
        topY: panel.solo !== "" ? panel.soloY : toY
        toX: panel.subX
        toW: panel.subW
        toY: panel.solo !== "" ? (typing ? panel.soloY : panel.soloTop(targetH)) : typing ? Theme.barHeight + 4 : Theme.barHeight + 4 + panel.square + panel.gap     // under the clock
        corner: panel.corner
        square: true
        tileW: panel.tileW
        tileH: panel.tileW * panel.tileRatio
    }
    TorchFader { id: torchFader }
    BtPanel {
        z: 1
        id: btPanel
        topY: panel.solo !== "" ? panel.soloY : toY
        toX: panel.subX
        toW: panel.subW
        toY: panel.solo !== "" ? (typing ? panel.soloY : panel.soloTop(targetH)) : typing ? Theme.barHeight + 4 : Theme.barHeight + 4 + panel.square + panel.gap
        corner: panel.corner
        square: true
        tileW: panel.tileW
        tileH: panel.tileW * panel.tileRatio
    }
    TailscalePanel {
        z: 1
        id: tsPanel
        topY: panel.solo !== "" ? panel.soloY : toY
        toX: panel.subX
        toW: panel.subW
        toY: panel.solo !== "" ? panel.soloTop(targetH) : Theme.barHeight + 4 + panel.square + panel.gap
        corner: panel.corner
        square: true
        tileW: panel.tileW
        tileH: panel.tileW * panel.tileRatio
    }
    SettingsPanel {
        id: hyprPanel
        toX: panel.subX
        toW: panel.subW
        // under the clock; on its side there is no height for both: over it
        toBottom: panel.solo !== "" ? panel.height - Theme.navHeight - 10 : panel.low ? panel.height - 14 : lastRow.y - 12
        toY: panel.solo !== "" ? panel.soloTop(targetH) : topLimit
        square: true
        corner: panel.corner
        topLimit: panel.solo !== "" ? panel.soloY : Theme.barHeight + 4 + (panel.low ? 0 : panel.square + panel.gap)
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

    Timer {
        interval: 700; repeat: true
        running: !panel.dragging && !springAnim.running && !easeAnim.running && !arrive.running && !settle.running
                 && panel.progress > 0 && Math.abs(panel.progress - Math.round(panel.progress)) > 0.02
        onTriggered: panel.goTo(Math.max(0, Math.min(1, Math.round(panel.progress))) + (panel.more > 0.5 ? 1 : 0))
    }
    Timer {
        interval: 2000; repeat: true
        running: panel.expanded
        onTriggered: Status.refreshUsb()
    }

    FetchPanel { id: fetchPanel; button: fetchBar; square: true; pass: (x, y) => panel.rowTap(x, y); boxWidth: powerButton.x - 12 }
    ProfilePanel { id: profilePanel; button: photoButton; square: true; pass: (x, y) => panel.rowTap(x, y); boxX: lastRow.x; boxWidth: powerButton.x - 12; onLeave: panel.close() }
    PowerMenu {
        id: powerMenu
        button: panel.solo !== "" ? soloSpot : powerButton
        level: panel.solo !== ""
        boxX: panel.solo === "" ? -1 : panel.soloX
        toLeft: true
        square: true
        pass: (x, y) => panel.solo === "" && panel.rowTap(x, y)
        onChosen: key => {
            panel.close()
            if (key === "lock") Status.lock()
            else if (key === "reboot") Status.reboot()
            else Status.poweroff()
        }
    }
    Loader {
        id: ghost
        z: 200
        active: panel.dragId !== ""      // ready before it is needed
        visible: panel.dragOn
        enabled: false
        width: panel.dragSize.width; height: panel.dragSize.height
        x: panel.dragAt.x - width / 2
        y: panel.dragAt.y - height / 2
        sourceComponent: tiles[panel.dragId] ?? null
        scale: dropAnim.running ? 1 : 1.12
        Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
    }
    FocusRing {
        want: panel.focused
        rectOf: it => panel.focusRect(it)
        radius: panel.corner
        z: Theme.neo ? -1 : 100
        // not while it slides in
        opacity: Math.max(0, Math.min(1, (panel.p1 - 0.9) * 10))
        visible: panel.shown > 0 && panel.solo === ""
    }
}
