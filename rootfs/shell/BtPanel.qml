// Bluetooth panel of the quick settings (QuickPanel.qml): a long press on the
// Bluetooth button grows it into this panel, the way the Wi-Fi button does
// (WifiPanel.qml: same card, spring and pills). Black, white and mint.
//
//   · a pairing request (code to compare, PIN to type), only while there is one
//   · my devices: the connected ones are white pills, the others grey; a tap
//     connects / disconnects, "⋯" shows Desemparejar (asks twice)
//   · nearby devices: a tap pairs, trusts and connects; three shown, and an
//     arrow that unfolds the rest
//   · at the bottom: search again, and "Hecho"
//
// Talks to BlueZ through Quickshell.Bluetooth (D-Bus, no polling). Pairing
// needs an agent, which Quickshell does not have: BtAgent.qml. It searches
// for scanSeconds when opened; the logic comes from the laptop's panel.
import Quickshell
import Quickshell.Bluetooth
import QtQuick
import QtQuick.Effects
import QtQuick.Layouts

Item {
    id: bp
    readonly property Item boxItem: box
    readonly property rect goal: Qt.rect(toX, toY, toW, targetH)     // where it ends up
    anchors.fill: parent

    // where it ends up (set by QuickPanel): left edge, width, top
    property real toX: 0
    property real toW: 300
    property real toY: 80
    // size of the quick settings' buttons: the bottom buttons take it
    property real tileW: 120
    property real tileH: 74

    // ── open / close: t 0 (the button) .. 1 (the panel) ─────────────────
    property real t: 0
    property bool isOpen: false
    readonly property bool shown: t > 0.001
    property rect from: Qt.rect(0, 0, 0, 0)
    property real fromRadius: 20
    property color fromColor: Theme.qsWhite
    // the "tarjeta" theme: square corners, eased with a bounce, the same both ways
    property bool square: false
    property real corner: 40
    readonly property int easeMs: 420
    function rad(n) { return Theme.flat ? 0 : square ? Theme.glass ? Math.min(n, Theme.mango ? 24 : 18) : Math.min(n, 6) : Theme.r(n) }

    function openFrom(tile) {
        from = tile.mapToItem(bp, 0, 0, tile.width, tile.height)
        fromRadius = tile.radius
        fromColor = tile.bg
        showAll = false; menuFor = ""; armedFor = ""; failedAddr = ""
        flick.contentY = 0
        isOpen = true
        closeAnim.stop(); (square ? openEase : openAnim).restart()
        startScan()
    }
    function leave() {            // nothing is left half done behind a closed panel
        isOpen = false
        stopScan(); stopTyping()
        if (agent.kind !== "") rejectRequest()
    }
    function close() {
        if (!isOpen) return
        leave()
        openAnim.stop(); openEase.stop(); closeAnim.restart()
    }
    function dismiss() {          // the quick settings closed: at once
        if (isOpen) leave()
        openAnim.stop(); openEase.stop(); closeAnim.stop(); t = 0
    }
    // the island's card animation, as in WifiPanel.qml
    SpringAnimation { id: openAnim; target: bp; property: "t"; to: 1
                      spring: 3.2; damping: 0.3; mass: 1; epsilon: 0.002 }
    NumberAnimation { id: closeAnim; target: bp; property: "t"; to: 0
                      duration: bp.square ? bp.easeMs : Theme.animShrink
                      easing.type: bp.square ? Easing.InBack : Easing.OutCubic
                      easing.overshoot: 1.7 }
    NumberAnimation { id: openEase; target: bp; property: "t"; to: 1
                      duration: bp.easeMs; easing.type: Easing.OutBack; easing.overshoot: 1.7 }

    // ── adapter and devices ─────────────────────────────────────────────
    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property bool powered: adapter !== null && adapter.enabled
    // settled: right after turning it on BlueZ refuses to search
    readonly property bool ready: adapter !== null && adapter.state === BluetoothAdapterState.Enabled
    readonly property bool scanning: powered && adapter.discovering
    readonly property var devices: adapter ? adapter.devices.values : []
    readonly property var known: devices.filter(d => d.paired || d.bonded)
        .sort((a, b) => (b.connected - a.connected) || a.name.localeCompare(b.name))
    // in the order they were found, so rows do not move under the finger;
    // nameless ones are nearly always beacons
    readonly property var nearby: devices.filter(d => !d.paired && !d.bonded && d.deviceName !== "")
    property bool showAll: false

    // ── searching ───────────────────────────────────────────────────────
    property int scanSeconds: 30
    property int scanLeft: 0
    property bool ownScan: false   // ours to stop, not another program's
    function requestScan() {
        if (!ready || adapter.discovering || scanGuard.running) return
        adapter.discovering = true
        ownScan = true
        scanGuard.restart()
    }
    function startScan() {
        if (!ready || !isOpen) return
        scanLeft = scanSeconds
        scanTimer.restart()
        requestScan()
    }
    function stopScan() {
        scanTimer.stop(); scanGuard.stop()
        scanLeft = 0
        if (ownScan && ready && adapter.discovering) adapter.discovering = false
        ownScan = false
    }
    onReadyChanged: ready ? startScan() : stopScan()
    Component.onDestruction: stopScan()
    Timer { id: scanGuard; interval: 1500 }     // `discovering` takes a moment to follow
    Timer {
        id: scanTimer
        interval: 1000; repeat: true
        onTriggered: {
            bp.scanLeft -= 1
            if (bp.scanLeft <= 0) bp.stopScan()
            else bp.requestScan()
        }
    }

    // ── pairing ─────────────────────────────────────────────────────────
    // pair() reports no error: done = paired and bonded; failed = `pairing`
    // ends without them, or too long
    property var pairDevice: null
    property bool pairQueued: false      // waiting for the agent
    property string failedAddr: ""
    property string failedText: ""

    BtAgent {
        id: agent
        // a pairing that needs no answer may end after the panel closes
        active: bp.isOpen || bp.pairDevice !== null
        pairingInProgress: bp.pairDevice !== null
        onReadyChanged: if (ready && bp.pairQueued && bp.pairDevice) {
            bp.pairQueued = false
            bp.pairDevice.pair()
        }
        onCanceled: if (bp.pairDevice) bp.pairFinished(false)
        onKindChanged: {
            codeInput.text = ""
            if (bp.entering) focusLater.restart()
            else bp.stopTyping()
        }
    }
    function fail(d, text) {
        failedAddr = d.address; failedText = text
        failedClear.restart()
    }
    Timer { id: failedClear; interval: 6000; onTriggered: bp.failedAddr = "" }

    function pair(d) {
        if (pairDevice) return
        failedAddr = ""
        stopScan()                       // the radio for the pairing alone
        pairDevice = d
        pairTimeout.restart()
        if (agent.ready) d.pair()
        else pairQueued = true
    }
    function pairFinished(ok) {
        const d = pairDevice
        pairTimeout.stop(); bondGrace.stop()
        pairQueued = false
        pairDevice = null
        agent.clear()
        if (!d) return
        if (ok) {
            d.trusted = true             // it may reconnect on its own
            if (!d.connected) d.connect()
        } else {
            if (d.pairing) d.cancelPair()
            fail(d, "No se pudo emparejar")
            console.warn("bluetooth: pairing failed: paired", d.paired, "bonded", d.bonded)
        }
    }
    function checkPair() {
        const d = pairDevice
        if (!d || pairQueued) return
        if (d.paired && d.bonded) pairFinished(true)
        else if (!d.pairing && !d.paired) pairFinished(false)
        else if (!d.pairing) bondGrace.restart()      // the bond may come a bit later
    }
    Connections {
        target: bp.pairDevice
        function onPairedChanged()  { bp.checkPair() }
        function onBondedChanged()  { bp.checkPair() }
        function onPairingChanged() { bp.checkPair() }
    }
    Timer { id: pairTimeout; interval: 40000; onTriggered: bp.pairFinished(false) }
    Timer {
        id: bondGrace
        interval: 4000
        onTriggered: if (bp.pairDevice) bp.pairFinished(bp.pairDevice.paired && bp.pairDevice.bonded)
    }

    function rejectRequest() {
        const k = agent.kind
        agent.reject()
        // BlueZ ends a refused one itself; the others are cancelled here
        if (k !== "confirm" && k !== "authorize" && pairDevice) pairFinished(false)
    }
    function answer() {
        if (!entering) agent.accept()
        else if (codeInput.text !== "") agent.sendCode(codeInput.text)
    }

    // ── my devices ──────────────────────────────────────────────────────
    property string menuFor: ""    // address whose "⋯" is open
    property string armedFor: ""   // address waiting for the second tap
    Timer { id: disarm; interval: 3000; onTriggered: bp.armedFor = "" }
    function unpair(d) {
        if (armedFor !== d.address) { armedFor = d.address; disarm.restart(); return }
        armedFor = ""; menuFor = ""
        d.forget()
    }

    // ── the keyboard (QuickPanel gives the layer keyboard focus) ────────
    readonly property bool entering: agent.kind === "pin" || agent.kind === "passkey"
    readonly property bool typing: isOpen && entering
    property bool typedHere: false
    function startTyping() {
        codeInput.forceActiveFocus()
        if (!Status.keyboardShown) { Status.setKeyboard(true); typedHere = true }
    }
    function stopTyping() {
        if (typedHere) { Status.setKeyboard(false); typedHere = false }
    }
    Timer { id: focusLater; interval: 60; onTriggered: if (bp.typing) bp.startTyping() }

    // BlueZ's freedesktop icon name -> Material Symbols
    function deviceIcon(icon) {
        const map = [["headset", "headset_mic"], ["headphones", "headphones"], ["audio", "speaker"],
                     ["keyboard", "keyboard"], ["mouse", "mouse"], ["gaming", "sports_esports"],
                     ["tablet", "tablet"], ["phone", "smartphone"], ["computer", "computer"],
                     ["video", "tv"], ["tv", "tv"], ["watch", "watch"], ["printer", "print"],
                     ["camera", "photo_camera"]]
        const m = map.find(p => (icon || "").includes(p[0]))
        return m ? m[1] : "bluetooth"
    }

    // ── drawing ─────────────────────────────────────────────────────────
    visible: shown

    // a tap outside closes this panel only (back to the quick settings)
    MouseArea { anchors.fill: parent; enabled: bp.isOpen; onClicked: bp.close() }

    readonly property real e: Math.max(0, Math.min(1, t))   // no overshoot for colours / fades
    property real topY: toY      // the highest it may go
    readonly property real maxH: height - topY - 24
    property real targetH: Math.min(maxH, body.implicitHeight + 36)
    Behavior on targetH {
        enabled: bp.isOpen && !openAnim.running && !openEase.running
        SpringAnimation { spring: 3.2; damping: bp.square ? 0.9 : 0.3; mass: 1; epsilon: 0.5 }
    }

    Item {
        id: box
        x: bp.from.x + (bp.toX - bp.from.x) * bp.e
        y: bp.from.y + (bp.toY - bp.from.y) * (bp.square ? bp.t : bp.e)
        width: bp.from.width + (bp.toW - bp.from.width) * bp.e
        height: Math.max(8, bp.from.height + (bp.targetH - bp.from.height) * bp.t)
        readonly property real radius: bp.square ? bp.corner : Theme.r(bp.fromRadius + (Theme.r(40) - bp.fromRadius) * bp.e)

        HardShadow { off: 6; opacity: bp.e }
        RectangularShadow {
            visible: !Theme.neo && !bp.square
            anchors.fill: bg
            radius: box.radius
            blur: 24
            offset: Qt.vector2d(0, 6)
            color: Theme.qsShadow
            opacity: bp.e
        }
        Rectangle {
            id: bg
            GlassEdge {}
            anchors.fill: parent
            radius: box.radius
            border { width: bp.square ? Theme.line(1) : Theme.line(0); color: bp.square ? Theme.hue(Theme.hair, Theme.edge("transparent")) : Theme.ink }
            color: bp.square ? Theme.hue(Theme.slabTop, Theme.pick("#f2000000", Theme.white)) : Theme.qsPanel
        }
        Rectangle {             // the button's own colour, fading out as it grows
            anchors.fill: parent
            radius: box.radius
            color: bp.fromColor
            opacity: 1 - Math.min(1, bp.e * 2.2)
        }
        // block taps from reaching the dim layer below
        MouseArea { anchors.fill: parent }

        Item {
            anchors.fill: parent
            clip: true
            opacity: Math.max(0, Math.min(1, bp.square ? bp.e * 2 - 1 : (bp.e - 0.35) / 0.65))

            ColumnLayout {
                id: body
                x: 18; y: 18
                width: bp.toW - 36
                spacing: 12

                // ── header ──────────────────────────────────────────────
                RowLayout {
                    id: header
                    Layout.fillWidth: true
                    spacing: 10
                    Text {
                        Layout.fillWidth: true
                        text: "Bluetooth"
                        color: Theme.qsInk
                        font { family: Theme.textFont; pixelSize: Theme.pad ? 26 : Theme.hue(17, 22); weight: Theme.pad ? Font.Bold : Theme.hue(Font.Normal, Font.DemiBold); capitalization: Theme.thin ? Font.AllUppercase : Font.MixedCase; letterSpacing: Theme.thin ? 3 : 0 }
                    }
                    Rectangle {     // searching dot
                        visible: bp.scanning
                        width: 8; height: 8; radius: bp.rad(4)
                        color: Theme.qsMint
                        SequentialAnimation on opacity {
                            running: bp.isOpen && bp.scanning; loops: Animation.Infinite
                            NumberAnimation { to: 0.2; duration: 500 }
                            NumberAnimation { to: 1; duration: 500 }
                        }
                    }
                    Rectangle {     // on / off switch
                        visible: bp.adapter !== null
                        implicitWidth: Theme.pad ? 56 : 52; implicitHeight: 30; radius: bp.rad(15)
                        color: bp.powered ? Theme.qsMint : Theme.qsOff
                        border.width: Theme.pad ? 0 : Theme.line(1)
                        border.color: Theme.edge(bp.powered ? Theme.qsMint : Theme.qsHairline)
                        Behavior on color { ColorAnimation { duration: 160 } }
                        Rectangle {
                            width: Theme.pad ? 34 : 22; height: Theme.pad ? 26 : 22; radius: bp.rad(height / 2)
                            y: Theme.pad ? 2 : 4
                            x: bp.powered ? parent.width - width - y : y
                            color: Theme.pad ? "#ffffff" : bp.powered ? Theme.qsMintInk : Theme.qsOffInk
                            Behavior on x { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                        }
                        TapHandler { onTapped: Status.setBluetooth(!bp.powered) }
                    }
                }

                Text {
                    visible: !bp.powered
                    Layout.fillWidth: true
                    Layout.topMargin: 6; Layout.bottomMargin: 6
                    text: bp.adapter ? "El Bluetooth está apagado" : "No hay adaptador Bluetooth"
                    color: Theme.qsInkVariant
                    font { family: Theme.textFont; pixelSize: 14 }
                }

                // ── a pairing request ───────────────────────────────────
                Rectangle {
                    id: request
                    visible: agent.kind !== ""
                    Layout.fillWidth: true
                    implicitHeight: reqCol.implicitHeight + 32
                    radius: bp.rad(28)
                    color: "transparent"
                    border.width: Theme.line(1)
                    border.color: Theme.edge(Theme.qsMint)
                    readonly property string who: bp.pairDevice ? bp.pairDevice.name : "el otro dispositivo"

                    ColumnLayout {
                        id: reqCol
                        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 16 }
                        spacing: 12
                        Text {
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignHCenter
                            wrapMode: Text.WordWrap
                            text: agent.kind === "confirm"   ? "¿Aparece este código en " + request.who + "?"
                                : agent.kind === "display"   ? "Escribe este código en " + request.who
                                : agent.kind === "pin"       ? "Escribe el PIN de " + request.who
                                : agent.kind === "passkey"   ? "Escribe el código que muestra " + request.who
                                : agent.kind === "authorize" ? "Un dispositivo quiere emparejarse con el móvil"
                                : ""
                            color: Theme.qsRowInk
                            font { family: Theme.textFont; pixelSize: 14 }
                        }
                        Text {
                            visible: agent.kind === "confirm" || agent.kind === "display"
                            Layout.alignment: Qt.AlignHCenter
                            text: agent.code.replace(/^(\d{3})(\d{3})$/, "$1 $2")
                            color: Theme.qsMintText
                            font { family: Theme.textFont; pixelSize: 34; weight: Font.Bold; letterSpacing: 2 }
                        }
                        Rectangle {
                            visible: bp.entering
                            Layout.fillWidth: true
                            implicitHeight: 48
                            radius: bp.rad(24)
                            color: Theme.qsField
                            border.width: Theme.line(1)
                            border.color: Theme.edge(codeInput.activeFocus ? Theme.qsMint : Theme.qsHairline)
                            TextInput {
                                id: codeInput
                                anchors { fill: parent; leftMargin: 18; rightMargin: 18 }
                                verticalAlignment: TextInput.AlignVCenter
                                color: Theme.qsInk
                                font { family: Theme.textFont; pixelSize: 18; letterSpacing: 2 }
                                clip: true
                                selectByMouse: false
                                maximumLength: agent.kind === "passkey" ? 6 : 16
                                validator: RegularExpressionValidator {
                                    regularExpression: agent.kind === "passkey" ? /\d{0,6}/ : /[\x20-\x7e]{0,16}/
                                }
                                onAccepted: bp.answer()
                            }
                            TapHandler { onTapped: bp.startTyping() }
                        }
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 10
                            PanelButton {
                                Layout.fillWidth: true
                                label: agent.kind === "display" ? "Cancelar" : "Rechazar"
                                onClicked: bp.rejectRequest()
                            }
                            PanelButton {
                                visible: agent.kind !== "display"
                                Layout.fillWidth: true
                                primary: true
                                label: agent.kind === "authorize" ? "Aceptar"
                                     : agent.kind === "confirm" ? "Sí, es ese" : "Enviar"
                                enabled: !bp.entering || codeInput.text !== ""
                                onClicked: bp.answer()
                            }
                        }
                    }
                }

                // ── the devices: they scroll if they do not fit ─────────
                Flickable {
                    id: flick
                    visible: bp.powered
                    Layout.fillWidth: true
                    // what the header, the request and the buttons leave free
                    readonly property real room: bp.maxH - 36 - header.implicitHeight - buttons.implicitHeight - 6
                        - 2 * body.spacing - (request.visible ? request.implicitHeight + body.spacing : 0)
                    Layout.preferredHeight: Math.max(66, Math.min(list.implicitHeight, room))
                    contentHeight: list.implicitHeight
                    interactive: contentHeight > height
                    boundsBehavior: Flickable.StopAtBounds
                    clip: true

                    ColumnLayout {
                        id: list
                        width: flick.width
                        spacing: 8

                        Section { visible: bp.known.length > 0; text: "Mis dispositivos" }
                        Repeater {
                            model: ScriptModel { values: bp.known }     // keeps the rows across changes
                            delegate: DeviceRow { required property var modelData; device: modelData }
                        }

                        Section {
                            Layout.topMargin: bp.known.length > 0 ? 8 : 0
                            text: bp.scanning ? "Buscando cerca…" : "Dispositivos cercanos"
                        }
                        Text {
                            visible: bp.nearby.length === 0
                            Layout.fillWidth: true
                            Layout.leftMargin: 4
                            Layout.bottomMargin: 4
                            wrapMode: Text.WordWrap
                            text: bp.scanning ? "Pon el otro dispositivo en modo emparejamiento"
                                              : "No se ha encontrado ninguno"
                            color: Theme.qsInkVariant
                            font { family: Theme.textFont; pixelSize: 13 }
                        }
                        Repeater {
                            model: ScriptModel { values: bp.showAll ? bp.nearby : bp.nearby.slice(0, 3) }
                            delegate: DeviceRow { required property var modelData; device: modelData }
                        }

                        // the arrow: the rest of them
                        Item {
                            visible: bp.nearby.length > 3
                            Layout.fillWidth: true
                            implicitHeight: 34
                            Row {
                                anchors.centerIn: parent
                                spacing: 4
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: bp.showAll ? "Menos" : (bp.nearby.length - 3) + " más"
                                    color: Theme.qsInkVariant
                                    font { family: Theme.textFont; pixelSize: 13 }
                                }
                                Icon {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "expand_more"
                                    font.pixelSize: 24
                                    color: Theme.qsInkVariant
                                    rotation: bp.showAll ? 180 : 0
                                    Behavior on rotation { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                                }
                            }
                            TapHandler { onTapped: bp.showAll = !bp.showAll }
                        }
                    }
                }

                // ── bottom buttons ──────────────────────────────────────
                RowLayout {
                    id: buttons
                    Layout.fillWidth: true
                    Layout.topMargin: 6
                    spacing: 10
                    PanelButton {
                        tile: true
                        icon: "bluetooth_searching"
                        enabled: bp.ready && !bp.scanning && bp.pairDevice === null
                        onClicked: bp.startScan()
                    }
                    PanelButton {
                        tile: true
                        primary: true
                        label: "Hecho"
                        onClicked: bp.close()
                    }
                    Item { Layout.fillWidth: true }
                }
            }
        }
    }

    // ── pieces ──────────────────────────────────────────────────────────
    component Section: Text {
        Layout.leftMargin: 4
        color: Theme.qsInkVariant
        font { family: Theme.textFont; pixelSize: Theme.pad ? 14 : 11; weight: Font.Medium
               letterSpacing: Theme.pad ? 0 : 1.4; capitalization: Theme.pad ? Font.MixedCase : Font.AllUppercase }
    }

    component DeviceRow: ColumnLayout {
        id: row
        property var device: null
        readonly property string addr: device ? device.address : ""
        readonly property bool mine: device !== null && (device.paired || device.bonded)
        readonly property bool linked: device !== null && device.connected
        readonly property bool pairing: device !== null && (device.pairing || bp.pairDevice === device)
        readonly property bool busy: pairing || (device !== null
            && (device.state === BluetoothDeviceState.Connecting
                || device.state === BluetoothDeviceState.Disconnecting))
        readonly property bool failed: addr !== "" && bp.failedAddr === addr
        readonly property bool menu: mine && bp.menuFor === addr
        readonly property bool armed: menu && bp.armedFor === addr
        readonly property color ink: linked ? Theme.qsWhiteInk : Theme.qsRowInk
        Layout.fillWidth: true
        spacing: 8

        // a connection asked from here that ends disconnected: say so
        property bool wantConnect: false
        Connections {
            target: row.device
            function onStateChanged() {
                if (!row.wantConnect) return
                if (row.device.state === BluetoothDeviceState.Connected) row.wantConnect = false
                else if (row.device.state === BluetoothDeviceState.Disconnected) {
                    row.wantConnect = false
                    bp.fail(row.device, "No se pudo conectar")
                }
            }
        }
        function tapped() {
            if (busy) return
            if (!mine) { bp.pair(device); return }
            if (linked) { device.disconnect(); return }
            bp.failedAddr = ""
            bp.stopScan()
            wantConnect = true
            device.connect()
        }

        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 58
            radius: bp.rad(height / 2)
            color: row.linked ? (tap.pressed ? Theme.qsWhitePress : Theme.qsWhite)
                 : tap.pressed ? Theme.qsRowPress : Theme.qsRow
            border.width: Theme.hue(1, Theme.line(row.pairing ? 1 : 0))
            border.color: Theme.mango && !row.pairing ? Theme.hair : Theme.edge(Theme.qsMint)
            Behavior on color { ColorAnimation { duration: 120 } }

            MouseArea { id: tap; anchors.fill: parent; onClicked: row.tapped() }

            RowLayout {
                anchors { fill: parent; leftMargin: 16; rightMargin: row.mine ? 6 : 18 }
                spacing: 14
                Icon {
                    text: bp.deviceIcon(row.device ? row.device.icon : "")
                    font.pixelSize: 24
                    color: row.ink
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1
                    Text {
                        Layout.fillWidth: true
                        text: row.device ? row.device.name : ""
                        elide: Text.ElideRight
                        color: row.ink
                        font { family: Theme.textFont; pixelSize: 15; weight: Font.Medium }
                    }
                    Text {
                        Layout.fillWidth: true
                        visible: text !== ""
                        elide: Text.ElideRight
                        text: !row.device ? ""
                            : row.failed ? bp.failedText
                            : row.pairing ? "Emparejando…"
                            : row.device.state === BluetoothDeviceState.Connecting ? "Conectando…"
                            : row.device.state === BluetoothDeviceState.Disconnecting ? "Desconectando…"
                            : row.linked ? "Conectado"
                            : row.mine ? "Emparejado" : ""
                        color: row.failed ? Theme.qsError
                             : row.linked ? Qt.rgba(0, 0, 0, 0.6)
                             : row.busy ? Theme.qsMintText : Theme.qsRowInkDim
                        font { family: Theme.textFont; pixelSize: 12 }
                    }
                }
                Text {      // battery, when the device tells it
                    visible: row.linked && row.device.batteryAvailable
                    text: visible ? Math.round(row.device.battery * 100) + "%" : ""
                    color: row.ink
                    font { family: Theme.textFont; pixelSize: 14; weight: Font.Medium }
                }
                Text {
                    visible: !row.mine && !row.busy
                    text: "Emparejar"
                    color: Theme.qsMintText
                    font { family: Theme.textFont; pixelSize: 13; weight: Font.DemiBold }
                }
                Icon {
                    visible: row.busy
                    Layout.rightMargin: row.mine ? 12 : 0
                    text: "progress_activity"
                    font.pixelSize: 22
                    color: row.linked ? row.ink : Theme.qsMintText
                    RotationAnimation on rotation {
                        running: bp.isOpen && row.busy
                        from: 0; to: 360; duration: 900; loops: Animation.Infinite
                    }
                }
                Item {      // ⋯
                    visible: row.mine && !row.busy
                    implicitWidth: 46; implicitHeight: 46
                    Icon {
                        anchors.centerIn: parent
                        text: row.menu ? "expand_less" : "more_horiz"
                        font.pixelSize: 24
                        color: row.ink
                    }
                    MouseArea {
                        anchors.fill: parent
                        onClicked: { bp.armedFor = ""; bp.menuFor = row.menu ? "" : row.addr }
                    }
                }
            }
        }
        PanelButton {
            visible: row.menu
            Layout.fillWidth: true
            primary: row.armed              // mint while it waits for the second tap
            icon: "link_off"
            label: row.armed ? "Toca otra vez para desemparejar" : "Desemparejar"
            onClicked: bp.unpair(row.device)
        }
    }

    component PanelButton: Rectangle {
        id: pb
        property string icon: ""
        property string label: ""
        property bool primary: false   // mint; else white
        property bool tile: false      // the size and squircle of a quick settings button
        signal clicked()
        implicitWidth: tile ? bp.tileW : 0
        implicitHeight: tile ? bp.tileH : 48
        radius: bp.rad(tile ? Math.round(Math.min(width, height) * 0.4) : 24)
        color: primary ? (tap.pressed ? Qt.darker(Theme.qsMint, 1.2) : Theme.qsMint)
                       : (tap.pressed ? Theme.qsPlainPress : Theme.qsPlain)
        Behavior on color { ColorAnimation { duration: 120 } }
        opacity: enabled ? 1 : 0.4
        border { width: Theme.hue(1, Theme.line(0)); color: Theme.hue(Theme.hair, Theme.ink) }
        HardShadow { off: 4; visible: Theme.hard && pb.enabled && pb.tile }
        scale: tap.pressed ? 0.97 : 1
        Behavior on scale { NumberAnimation { duration: 120 } }
        Row {
            anchors.centerIn: parent
            spacing: 8
            Icon {
                visible: pb.icon !== ""
                anchors.verticalCenter: parent.verticalCenter
                text: pb.icon
                font.pixelSize: pb.tile ? 32 : 20
                color: pb.primary ? Theme.qsMintInk : Theme.qsPlainInk
            }
            Text {
                visible: pb.label !== ""
                anchors.verticalCenter: parent.verticalCenter
                text: pb.label
                color: pb.primary ? Theme.qsMintInk : Theme.qsPlainInk
                font { family: Theme.textFont; pixelSize: pb.tile ? 17 : 15; weight: Font.DemiBold }
            }
        }
        TapHandler { id: tap; enabled: pb.enabled; onTapped: pb.clicked() }
    }
}
