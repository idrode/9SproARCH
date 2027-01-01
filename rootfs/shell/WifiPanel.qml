// Wi-Fi panel of the quick settings (QuickPanel.qml): a long press on the
// Wi-Fi button turns the quick settings into it: it grows out of the button
// (position, size, corner radius and colour morph) into the quick settings'
// own card, black like it, with the island's spring (bounce) and eased close.
//
//   · the network we are on (white pill), then the others (grey pills): the three strongest,
//     and an arrow that unfolds the rest
//   · tap a saved or open network to join it; a protected new one asks
//     for its password in place (the keyboard comes up)
//   · at the bottom: a QR button (the network as a QR code, the one phones
//     read with the camera; icon only) and "Hecho"
//
// Talks to iwd through scripts/nx769j-wifi (D-Bus, no root). iwd keeps
// passwords where only root can read them, so the QR code uses the ones
// typed here; for a network joined before, it asks for it once.
import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import "qr.js" as QR

Item {
    id: wp
    readonly property Item boxItem: box
    readonly property rect goal: Qt.rect(toX, toY, toW, targetH)     // where it ends up
    anchors.fill: parent

    // where it ends up (set by QuickPanel): left edge, width, top
    property real toX: 0
    property real toW: 300
    property real toY: 80
    property real corner: 40      // the open card's
    // the "tarjeta" theme: square corners, and it unrolls eased, without bounce,
    // like the sound faders next to it
    property bool square: false
    readonly property int easeMs: 420
    function rad(n) { return Theme.flat ? 0 : square ? Theme.glass ? Math.min(n, Theme.mango ? 24 : 18) : Math.min(n, 6) : Theme.r(n) }
    // size of the quick settings' buttons (QuickPanel passes the Wi-Fi tile's):
    // the bottom buttons take it
    property real tileW: 120
    property real tileH: 74

    // ── open / close: t 0 (the button) .. 1 (the panel) ─────────────────
    property real t: 0
    property bool isOpen: false
    readonly property bool shown: t > 0.001
    property rect from: Qt.rect(0, 0, 0, 0)
    property real fromRadius: 20
    property color fromColor: Theme.qsWhite

    function openFrom(tile) {
        from = tile.mapToItem(wp, 0, 0, tile.width, tile.height)
        fromRadius = tile.radius
        fromColor = tile.bg
        showAll = false; askFor = ""; error = ""; qrMode = false; qrAsk = false
        isOpen = true
        closeAnim.stop(); (square ? openEase : openAnim).restart()
        refresh(); scan.running = true
    }
    function close() {
        if (!isOpen) return
        isOpen = false
        stopTyping()
        openAnim.stop(); openEase.stop(); closeAnim.restart()
    }
    function dismiss() {          // the quick settings closed: at once
        isOpen = false; stopTyping()
        openAnim.stop(); openEase.stop(); closeAnim.stop(); t = 0
    }
    // the island's card animation (Island.qml springOpen / easeClose):
    // a spring that bounces a little past full size, closed eased
    SpringAnimation { id: openAnim; target: wp; property: "t"; to: 1
                      spring: 3.2; damping: 0.3; mass: 1; epsilon: 0.002 }
    NumberAnimation { id: closeAnim; target: wp; property: "t"; to: 0
                      duration: wp.square ? wp.easeMs : Theme.animShrink
                      easing.type: wp.square ? Easing.InBack : Easing.OutCubic
                      easing.overshoot: 1.7 }
    NumberAnimation { id: openEase; target: wp; property: "t"; to: 1
                      duration: wp.easeMs; easing.type: Easing.OutBack; easing.overshoot: 1.7 }

    // ── iwd's view ──────────────────────────────────────────────────────
    readonly property string tool: Quickshell.shellDir + "/scripts/nx769j-wifi"
    property var info: null        // { powered, scanning, connected, networks }
    readonly property var nets: info ? info.networks : []
    readonly property var shownNets: showAll ? nets : nets.slice(0, 3)
    property bool showAll: false

    function refresh() { if (!lister.running) lister.running = true }
    Process {
        id: lister
        command: [wp.tool, "list"]
        stdout: StdioCollector {
            onStreamFinished: { try { wp.info = JSON.parse(text) } catch (e) {} }
        }
    }
    Process { id: scan; command: [wp.tool, "scan"] }
    Timer { interval: 2500; repeat: true; running: wp.isOpen; onTriggered: wp.refresh() }
    Timer { interval: 10000; repeat: true; running: wp.isOpen; onTriggered: scan.running = true }

    // ── joining ─────────────────────────────────────────────────────────
    property string busy: ""       // path of the network being joined
    property string askFor: ""     // path of the network asking for its password
    property string error: ""
    function tapNetwork(n) {
        error = ""
        if (busy !== "") return
        if (n.known || n.security === "open") { join(n.path, ""); return }
        askFor = askFor === n.path ? "" : n.path
        if (askFor === "") stopTyping()
    }
    function join(path, psk) {
        busy = path; error = ""
        joiner.environment = { "NX769J_PSK": psk }
        joiner.command = [wp.tool, "connect", path]
        joiner.running = true
    }
    Process {
        id: joiner
        stdout: StdioCollector {
            onStreamFinished: {
                let r = { ok: false, error: "failed" }
                try { r = JSON.parse(text) } catch (e) {}
                const path = wp.busy
                wp.busy = ""
                if (r.ok) { wp.askFor = ""; wp.stopTyping() }
                else if (r.error === "need-passphrase") wp.askFor = path
                else wp.error = r.error === "wrong-passphrase" ? "Contraseña incorrecta" : "No se pudo conectar"
                wp.refresh(); Status.refreshWifi()
            }
        }
    }
    function setPower(on) {
        Status.setWifi(on)
        powerLater.restart()
    }
    Timer { id: powerLater; interval: 800; onTriggered: { wp.refresh(); scan.running = true } }

    // ── sharing ─────────────────────────────────────────────────────────
    property bool qrMode: false
    property bool qrAsk: false     // asking for the password of the current network
    property var qrCode: null
    function share() {
        const c = info ? info.connected : null
        if (!c) return
        qrMode = true; qrAsk = false; qrCode = null
        if (c.security === "open") { makeQr(""); return }
        pskReader.command = [wp.tool, "psk", c.ssid]
        pskReader.running = true
    }
    function makeQr(psk) {
        const c = info.connected
        qrCode = QR.encode(QR.wifiString(c.ssid, c.security, psk))
    }
    Process {
        id: pskReader
        stdout: StdioCollector { id: pskOut }
        onExited: code => {
            if (code === 0) wp.makeQr(pskOut.text.replace(/\n$/, ""))
            else wp.qrAsk = true
        }
    }
    function savePsk(psk) {
        const c = info.connected
        saver.environment = { "NX769J_PSK": psk }
        saver.command = [wp.tool, "savepsk", c.ssid]
        saver.running = true
        qrAsk = false; stopTyping()
        makeQr(psk)
    }
    Process { id: saver }

    // ── the keyboard (QuickPanel gives the layer keyboard focus) ────────
    readonly property bool typing: askFor !== "" || qrAsk
    property bool typedHere: false
    function startTyping(field) {
        field.forceActiveFocus()
        if (!Status.keyboardShown) { Status.setKeyboard(true); typedHere = true }
    }
    function stopTyping() {
        if (typedHere) { Status.setKeyboard(false); typedHere = false }
        askFor = ""; qrAsk = false
    }

    function sigIcon(dbm) {
        return dbm >= -60 ? "wifi-bold-3" : dbm >= -70 ? "wifi-bold-2" : "wifi-bold-1"
    }
    function clean(ssid) { return ssid.trim() }

    // ── drawing ─────────────────────────────────────────────────────────
    visible: shown

    // a tap outside closes this panel only (back to the quick settings)
    MouseArea { anchors.fill: parent; enabled: wp.isOpen; onClicked: wp.close() }

    readonly property real e: Math.max(0, Math.min(1, t))   // no overshoot for colours / fades
    property real topY: toY      // the highest it may go
    readonly property real maxH: height - topY - 24
    property real targetH: Math.min(maxH, body.implicitHeight + 36)
    // unfolding more networks or switching to the QR: the island's spring
    Behavior on targetH {
        enabled: wp.isOpen && !openAnim.running && !openEase.running
        SpringAnimation { spring: 3.2; damping: wp.square ? 0.9 : 0.3; mass: 1; epsilon: 0.5 }
    }

    Item {
        id: box
        // sideways it stops at the card (no overshoot past the screen's
        // edges); the spring's bounce shows in the height only
        x: wp.from.x + (wp.toX - wp.from.x) * wp.e
        y: wp.from.y + (wp.toY - wp.from.y) * (wp.square ? wp.t : wp.e)
        width: wp.from.width + (wp.toW - wp.from.width) * wp.e
        height: Math.max(8, wp.from.height + (wp.targetH - wp.from.height) * wp.t)
        readonly property real radius: wp.square ? wp.corner : Theme.r(wp.fromRadius + (Theme.r(wp.corner) - wp.fromRadius) * wp.e)   // the card's

        HardShadow { off: 6; opacity: wp.e }
        RectangularShadow {
            visible: !Theme.neo && !wp.square
            anchors.fill: bg
            radius: box.radius
            blur: 24
            offset: Qt.vector2d(0, 6)
            color: Theme.qsShadow
            opacity: wp.e
        }
        Rectangle {
            id: bg
            GlassEdge {}
            anchors.fill: parent
            radius: box.radius
            color: wp.square ? Theme.hue(Theme.slabTop, Theme.pick("#f2000000", Theme.white)) : Theme.qsPanel    // black, like the quick settings card
            border { width: wp.square ? Theme.line(1) : Theme.line(0); color: wp.square ? Theme.hue(Theme.hair, Theme.edge("transparent")) : Theme.ink }
        }
        Rectangle {             // the button's own colour, fading out as it grows
            anchors.fill: parent
            radius: box.radius
            color: wp.fromColor
            opacity: 1 - Math.min(1, wp.e * 2.2)
        }
        // block taps from reaching the dim layer below
        MouseArea { anchors.fill: parent }

        Item {
            anchors.fill: parent
            clip: true
            opacity: Math.max(0, Math.min(1, wp.square ? wp.e * 2 - 1 : (wp.e - 0.35) / 0.65))

            ColumnLayout {
                id: body
                x: 18; y: 18
                width: wp.toW - 36
                spacing: 12

                // ── header ──────────────────────────────────────────────
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10
                    Text {
                        Layout.fillWidth: true
                        text: wp.qrMode ? "Compartir Wi‑Fi" : "Wi‑Fi"
                        color: Theme.qsInk
                        font { family: Theme.textFont; pixelSize: Theme.pad ? 26 : Theme.hue(17, 22); weight: Theme.pad ? Font.Bold : Theme.hue(Font.Normal, Font.DemiBold); capitalization: Theme.thin ? Font.AllUppercase : Font.MixedCase; letterSpacing: Theme.thin ? 3 : 0 }
                    }
                    // scanning dot
                    Rectangle {
                        visible: !wp.qrMode && wp.info !== null && wp.info.scanning
                        width: 8; height: 8; radius: wp.rad(4)
                        color: Theme.qsMint
                        SequentialAnimation on opacity {
                            running: parent.visible; loops: Animation.Infinite
                            NumberAnimation { to: 0.2; duration: 500 }
                            NumberAnimation { to: 1; duration: 500 }
                        }
                    }
                    // on / off switch
                    Rectangle {
                        visible: !wp.qrMode
                        readonly property bool on: wp.info ? wp.info.powered : Status.wifiPowered
                        implicitWidth: Theme.pad ? 56 : 52; implicitHeight: 30; radius: wp.rad(15)
                        color: on ? Theme.qsMint : Theme.qsOff
                        border.width: Theme.pad ? 0 : Theme.line(1)
                        border.color: Theme.edge(on ? Theme.qsMint : Theme.qsHairline)
                        Behavior on color { ColorAnimation { duration: 160 } }
                        Rectangle {
                            width: Theme.pad ? 34 : 22; height: Theme.pad ? 26 : 22; radius: wp.rad(height / 2)
                            y: Theme.pad ? 2 : 4
                            x: parent.on ? parent.width - width - y : y
                            color: Theme.pad ? "#ffffff" : parent.on ? Theme.qsMintInk : Theme.qsOffInk
                            Behavior on x { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                        }
                        TapHandler { onTapped: wp.setPower(!parent.on) }
                    }
                }

                // ── list ────────────────────────────────────────────────
                ColumnLayout {
                    visible: !wp.qrMode
                    Layout.fillWidth: true
                    spacing: 8

                    Text {
                        visible: wp.info !== null && !wp.info.powered
                        Layout.fillWidth: true
                        Layout.topMargin: 6; Layout.bottomMargin: 6
                        text: "El Wi‑Fi está apagado"
                        color: Theme.qsInkVariant
                        font { family: Theme.textFont; pixelSize: 14 }
                    }

                    NetRow {
                        visible: wp.info !== null && wp.info.connected !== null
                        net: wp.info ? wp.info.connected : null
                        current: true
                    }

                    Text {
                        visible: wp.info !== null && wp.info.powered
                        Layout.leftMargin: 4
                        Layout.topMargin: 4
                        text: wp.nets.length ? "Redes disponibles" : "Buscando redes…"
                        color: Theme.qsInkVariant
                        font { family: Theme.textFont; pixelSize: Theme.pad ? 14 : 11; weight: Font.Medium
                               letterSpacing: Theme.pad ? 0 : 1.4; capitalization: Theme.pad ? Font.MixedCase : Font.AllUppercase }
                    }

                    // the others; all of them scroll if they do not fit
                    Flickable {
                        id: flick
                        Layout.fillWidth: true
                        // five rows at most, then it scrolls
                        Layout.preferredHeight: Math.min(netCol.implicitHeight, 5 * 66 - 8)
                        contentHeight: netCol.implicitHeight
                        interactive: contentHeight > height
                        boundsBehavior: Flickable.StopAtBounds
                        clip: true
                        ColumnLayout {
                            id: netCol
                            width: flick.width
                            spacing: 8
                            Repeater {
                                model: wp.shownNets
                                delegate: NetRow {
                                    required property var modelData
                                    net: modelData
                                }
                            }
                        }
                    }

                    // the arrow: the rest of the networks
                    Item {
                        visible: wp.nets.length > 3
                        Layout.fillWidth: true
                        implicitHeight: 34
                        Row {
                            anchors.centerIn: parent
                            spacing: 4
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: wp.showAll ? "Menos" : (wp.nets.length - 3) + " más"
                                color: Theme.qsInkVariant
                                font { family: Theme.textFont; pixelSize: 13 }
                            }
                            Icon {
                                anchors.verticalCenter: parent.verticalCenter
                                text: "expand_more"
                                font.pixelSize: 24
                                color: Theme.qsInkVariant
                                rotation: wp.showAll ? 180 : 0
                                Behavior on rotation { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                            }
                        }
                        TapHandler { onTapped: wp.showAll = !wp.showAll }
                    }

                    Text {
                        visible: wp.error !== ""
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        text: wp.error
                        color: Theme.qsError
                        font { family: Theme.textFont; pixelSize: 13 }
                    }
                }

                // ── QR ──────────────────────────────────────────────────
                ColumnLayout {
                    visible: wp.qrMode
                    Layout.fillWidth: true
                    spacing: 12

                    Rectangle {
                        id: qrBox
                        visible: wp.qrCode !== null
                        Layout.alignment: Qt.AlignHCenter
                        readonly property real cell: wp.qrCode ? Math.floor(Math.min(220, wp.toW - 120) / (wp.qrCode.size + 4)) : 1
                        implicitWidth: wp.qrCode ? cell * (wp.qrCode.size + 4) : 0
                        implicitHeight: implicitWidth
                        radius: wp.rad(18)
                        color: "#ffffff"
                        Grid {
                            anchors.centerIn: parent
                            columns: wp.qrCode ? wp.qrCode.size : 1
                            Repeater {
                                model: wp.qrCode ? wp.qrCode.size * wp.qrCode.size : 0
                                Rectangle {
                                    required property int index
                                    readonly property int n: wp.qrCode.size
                                    width: qrBox.cell; height: width
                                    color: wp.qrCode.modules[Math.floor(index / n)][index % n] ? "#000000" : "#ffffff"
                                }
                            }
                        }
                    }
                    Text {
                        visible: wp.qrCode !== null
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        text: wp.info && wp.info.connected ? wp.clean(wp.info.connected.ssid) : ""
                        color: Theme.qsInk
                        font { family: Theme.textFont; pixelSize: 16; weight: Font.DemiBold }
                    }
                    Text {
                        visible: wp.qrCode !== null
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.WordWrap
                        text: "Escanéalo con la cámara de otro móvil para unirte"
                        color: Theme.qsInkVariant
                        font { family: Theme.textFont; pixelSize: 13 }
                    }

                    // a network joined before: its password, once (only the field)
                    PassField {
                        id: qrField
                        visible: wp.qrAsk
                        Layout.fillWidth: true
                        action: "Crear"
                        onSubmit: psk => wp.savePsk(psk)
                    }
                }

                // ── bottom buttons ──────────────────────────────────────
                RowLayout {
                    Layout.fillWidth: true
                    Layout.topMargin: 6
                    spacing: 10
                    PanelButton {
                        tile: true
                        Layout.fillWidth: wp.square
                        icon: wp.qrMode ? "arrow_back" : "qr_code_2"   // icon only
                        enabled: wp.qrMode || (wp.info !== null && wp.info.connected !== null)
                        onClicked: {
                            if (wp.qrMode) { wp.qrMode = false; wp.stopTyping() }
                            else wp.share()
                        }
                    }
                    PanelButton {
                        tile: true
                        Layout.fillWidth: wp.square
                        primary: true          // mint
                        label: "Hecho"
                        onClicked: wp.close()
                    }
                    Item { visible: !wp.square; Layout.fillWidth: true }   // the right side stays empty
                }
            }
        }
    }

    // ── pieces ──────────────────────────────────────────────────────────
    component NetRow: ColumnLayout {
        id: row
        property var net: null
        property bool current: false
        readonly property bool asking: net !== null && wp.askFor === net.path
        readonly property bool joining: net !== null && wp.busy === net.path
        Layout.fillWidth: true
        spacing: 8

        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 58
            radius: wp.rad(height / 2)          // a pill
            color: row.current ? Theme.qsWhite
                 : rowTap.pressed ? Theme.qsRowPress : Theme.qsRow
            border.width: Theme.hue(1, Theme.line(row.asking ? 1 : 0))
            border.color: Theme.mango && !row.asking ? Theme.hair : Theme.edge(Theme.qsMint)
            Behavior on color { ColorAnimation { duration: 120 } }

            RowLayout {
                anchors { fill: parent; leftMargin: 16; rightMargin: 16 }
                spacing: 14
                SymIcon {
                    name: row.net ? wp.sigIcon(row.net.dbm) : ""
                    line: ({ "wifi-bold-3": "wifi", "wifi-bold-2": "wifi_2_bar", "wifi-bold-1": "wifi_1_bar" })[name] ?? ""
                    size: 24
                    color: row.current ? Theme.qsWhiteInk : Theme.qsRowInk
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1
                    Text {
                        Layout.fillWidth: true
                        text: row.net ? wp.clean(row.net.ssid) : ""
                        elide: Text.ElideRight
                        color: row.current ? Theme.qsWhiteInk : Theme.qsRowInk
                        font { family: Theme.textFont; pixelSize: 15; weight: Font.Medium }
                    }
                    Text {
                        Layout.fillWidth: true
                        visible: text !== ""
                        text: !row.net ? ""
                            : row.joining ? "Conectando…"
                            : row.current ? "Conectado"
                            : row.net.known ? "Guardada"
                            : row.net.security === "open" ? "Abierta" : ""
                        color: row.current ? Qt.rgba(0, 0, 0, 0.6)
                             : row.joining ? Theme.qsMintText : Theme.qsRowInkDim
                        font { family: Theme.textFont; pixelSize: 12 }
                    }
                }
                SymIcon {
                    visible: row.net !== null && row.net.security !== "open"
                    name: "lock-min"; line: "lock"
                    size: 18
                    color: row.current ? Qt.rgba(0, 0, 0, 0.55) : Theme.qsRowInkDim70
                }
            }
            TapHandler {
                id: rowTap
                enabled: !row.current
                onTapped: wp.tapNetwork(row.net)
            }
        }
        PassField {
            id: pass
            visible: row.asking
            Layout.fillWidth: true
            action: "Conectar"
            busy: row.joining
            onSubmit: psk => wp.join(row.net.path, psk)
            onVisibleChanged: if (visible) { clear(); focusLater.restart() }
        }
        Timer { id: focusLater; interval: 60; onTriggered: pass.focusField() }
    }

    component PassField: RowLayout {
        id: pf
        property string action: "OK"
        property bool busy: false
        property bool reveal: false
        signal submit(string psk)
        function clear() { input.text = ""; reveal = false }
        function focusField() { wp.startTyping(input) }
        spacing: 8
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 48
            radius: wp.rad(24)
            color: Theme.qsField
            border.width: Theme.line(1)
            border.color: Theme.edge(input.activeFocus ? Theme.qsMint : Theme.qsHairline)
            TextInput {
                id: input
                anchors { fill: parent; leftMargin: 18; rightMargin: 44 }
                verticalAlignment: TextInput.AlignVCenter
                color: Theme.qsInk
                font { family: Theme.textFont; pixelSize: 16 }
                echoMode: pf.reveal ? TextInput.Normal : TextInput.Password
                clip: true
                selectByMouse: false
                onAccepted: if (text.length) pf.submit(text)
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: input.text === ""
                    text: "Contraseña"
                    color: Theme.qsFaint
                    font: input.font
                }
            }
            TapHandler { onTapped: wp.startTyping(input) }
            Icon {
                anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                text: pf.reveal ? "visibility_off" : "visibility"
                font.pixelSize: 20
                color: Theme.qsInkVariant
                TapHandler { onTapped: pf.reveal = !pf.reveal }
            }
        }
        PanelButton {
            implicitWidth: 104
            primary: true
            label: pf.busy ? "…" : pf.action
            enabled: !pf.busy && input.text.length > 0
            onClicked: pf.submit(input.text)
        }
    }

    component PanelButton: Rectangle {
        id: pb
        property string icon: ""
        property string label: ""
        property bool primary: false
        property bool tile: false      // the size and squircle of a quick settings button
        readonly property bool mint: primary && tile
        signal clicked()
        implicitWidth: tile ? wp.tileW : 0
        implicitHeight: tile ? wp.tileH : 48
        radius: wp.rad(tile ? Math.round(Math.min(width, height) * 0.4) : 24)
        // white with black text; the bottom "Hecho" mint
        color: mint ? (tap.pressed ? Qt.darker(Theme.qsMint, 1.2) : Theme.qsMint)
                    : (tap.pressed ? Theme.qsPlainPress : Theme.qsPlain)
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
                font.pixelSize: pb.label === "" ? (pb.tile ? 32 : 26) : 20
                color: pb.mint ? Theme.qsMintInk : Theme.qsPlainInk
            }
            Text {
                visible: pb.label !== ""
                anchors.verticalCenter: parent.verticalCenter
                text: pb.label
                color: pb.mint ? Theme.qsMintInk : Theme.qsPlainInk
                font { family: Theme.textFont; pixelSize: pb.tile ? 17 : 15; weight: Font.DemiBold }
            }
        }
        TapHandler { id: tap; enabled: pb.enabled; onTapped: pb.clicked() }
    }
}
