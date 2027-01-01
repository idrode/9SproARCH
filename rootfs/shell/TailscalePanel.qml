// Tailscale panel of the quick settings (QuickPanel.qml): a long press on the
// Tailscale button grows it into this panel, the way Wi-Fi and Bluetooth do
// (WifiPanel.qml, BtPanel.qml: same card, spring and pills).
//
//   · on / off
//   · the exit node: the one in use is the white pill, "Ninguno" = straight
//     to the internet; and, while one is in use, whether the local network
//     (Wi-Fi, the USB cable) stays reachable
//   · this phone as an exit node for the others (they see it once it is
//     approved in Tailscale's admin console). Tailscale does not allow both
//     at once: choosing one turns the other off
//   · the devices: this one, the ones online, the others with their last
//     time; a tap copies the address
//
// Reads `tailscale status --json` and the preferences every few seconds while
// open, changes with `tailscale set` (the user is its operator:
// tailscale-setup.sh).
import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Effects
import QtQuick.Layouts

Item {
    id: tp
    readonly property Item boxItem: box
    readonly property rect goal: Qt.rect(toX, toY, toW, targetH)     // where it ends up
    anchors.fill: parent

    // where it ends up (set by QuickPanel): left edge, width, top
    property real toX: 0
    property real toW: 300
    property real toY: 80
    // size of the quick settings' buttons: the bottom button takes it
    property real tileW: 120
    property real tileH: 74

    // ── open / close: t 0 (the button) .. 1 (the panel) ─────────────────
    property real t: 0
    property bool isOpen: false
    readonly property bool shown: t > 0.001
    property rect from: Qt.rect(0, 0, 0, 0)
    property real fromRadius: 20
    property color fromColor: Theme.qsVpnOn
    // the "tarjeta" theme: square corners, and it grows eased, the same both ways
    property bool square: false
    property real corner: 40
    readonly property int easeMs: 420
    function rad(n) { return Theme.flat ? 0 : square ? Theme.glass ? Math.min(n, Theme.mango ? 24 : 18) : Math.min(n, 6) : Theme.r(n) }

    function openFrom(tile) {
        from = tile.mapToItem(tp, 0, 0, tile.width, tile.height)
        fromRadius = tile.radius
        fromColor = tile.bg
        error = ""; copied = ""
        flick.contentY = 0
        isOpen = true
        closeAnim.stop(); (square ? openEase : openAnim).restart()
        refresh()
    }
    function close() {
        if (!isOpen) return
        isOpen = false
        openAnim.stop(); openEase.stop(); closeAnim.restart()
    }
    function dismiss() {          // the quick settings closed: at once
        isOpen = false
        openAnim.stop(); openEase.stop(); closeAnim.stop(); t = 0
    }
    SpringAnimation { id: openAnim; target: tp; property: "t"; to: 1
                      spring: 3.2; damping: 0.3; mass: 1; epsilon: 0.002 }
    NumberAnimation { id: closeAnim; target: tp; property: "t"; to: 0
                      duration: tp.square ? tp.easeMs : Theme.animShrink
                      easing.type: tp.square ? Easing.InBack : Easing.OutCubic
                      easing.overshoot: 1.7 }
    NumberAnimation { id: openEase; target: tp; property: "t"; to: 1
                      duration: tp.easeMs; easing.type: Easing.OutBack; easing.overshoot: 1.7 }

    // ── the network ─────────────────────────────────────────────────────
    readonly property bool up: Status.tailscaleUp
    property bool loaded: false
    property var devices: []            // this phone first, then online, then the rest
    property string exitId: ""          // the exit node in use
    property bool lanAccess: false
    property bool offering: false       // this phone offers itself ...
    property bool approved: false       // ... and the tailnet accepts it
    readonly property var exitNodes: devices.filter(d => d.canExit && !d.self)
    readonly property string exitName: devices.find(d => d.id === exitId)?.name ?? ""

    function device(p, self) {
        return {
            id: p.ID, self: self,
            // its name in the network: unique, unlike the host's own
            name: (p.DNSName || "").split(".")[0] || p.HostName,
            os: p.OS || "", ip: (p.TailscaleIPs ?? [])[0] ?? "",
            online: self || p.Online === true, seen: p.LastSeen ?? "",
            canExit: p.ExitNodeOption === true, exit: p.ExitNode === true,
        }
    }
    function read(text) {
        const [st, pr] = text.split("\n@@\n").map(s => JSON.parse(s))
        const peers = Object.values(st.Peer ?? {}).filter(p => !p.ShareeNode).map(p => device(p, false))
        peers.sort((a, b) => (b.online - a.online) || a.name.localeCompare(b.name))
        devices = (st.Self ? [device(st.Self, true)] : []).concat(peers)
        approved = st.Self?.ExitNodeOption === true
        exitId = pr.ExitNodeID || (peers.find(p => p.exit)?.id ?? "")
        lanAccess = pr.ExitNodeAllowLANAccess === true
        offering = (pr.AdvertiseRoutes ?? []).includes("0.0.0.0/0")
        loaded = true
    }
    function refresh() { if (!query.running && !setter.running) query.running = true }
    Process {
        id: query
        command: ["sh", "-c", "timeout 5 tailscale status --json && printf '\\n@@\\n' && timeout 5 tailscale debug prefs"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (setter.running) return          // older than the change being made
                try { tp.read(text) } catch (err) { console.warn("tailscale panel:", err) }
            }
        }
    }
    Timer { interval: 3000; repeat: true; running: tp.isOpen; onTriggered: { tp.refresh(); if (!setter.running && !Status.tailscaleConnecting) Status.refreshTailscale() } }
    onUpChanged: if (isOpen) refresh()

    // ── changes ─────────────────────────────────────────────────────────
    property string error: ""
    property string busy: ""            // what is being changed: an id, "none", "lan", "offer"
    Process {
        id: setter
        stderr: StdioCollector { id: setErr }
        onExited: code => {
            tp.error = code === 0 ? "" : (setErr.text.trim().split("\n")[0] || "No se pudo cambiar")
            if (code !== 0) console.warn("tailscale:", setErr.text.trim())
            tp.busy = ""
            later.restart()
        }
    }
    Timer { id: later; interval: 50; onTriggered: tp.refresh() }
    function change(what, args) {
        if (setter.running) return
        busy = what; error = ""
        setter.command = ["timeout", "15", "tailscale", "set"].concat(args)
        setter.running = true
    }
    // The local network stays reachable unless asked otherwise: without it an
    // exit node also cuts the laptop on the USB cable.
    function useExit(d) {
        if (d.id === exitId) return
        change(d.id, ["--exit-node=" + d.ip, "--exit-node-allow-lan-access=true"]
               .concat(offering ? ["--advertise-exit-node=false"] : []))
    }
    function noExit() { if (exitId !== "") change("none", ["--exit-node="]) }
    function setLan(on) { change("lan", ["--exit-node-allow-lan-access=" + on]) }
    function setOffer(on) {
        change("offer", ["--advertise-exit-node=" + on].concat(on && exitId !== "" ? ["--exit-node="] : []))
    }

    property string copied: ""
    Timer { id: uncopy; interval: 1500; onTriggered: tp.copied = "" }
    function copy(d) {
        Quickshell.execDetached(["wl-copy", d.ip])
        copied = d.id; uncopy.restart()
    }

    function ago(iso) {
        const s = (Date.now() - Date.parse(iso)) / 1000
        if (!(s >= 0) || s > 3e8) return "Desconectado"
        const n = s < 3600 ? [Math.max(1, Math.floor(s / 60)), "min"]
                : s < 86400 ? [Math.floor(s / 3600), "h"] : [Math.floor(s / 86400), "d"]
        return "Visto hace " + n[0] + " " + n[1]
    }
    function osIcon(d) {
        const os = d.os.toLowerCase()
        return d.self ? "smartphone" : /ipad|tab/i.test(d.name) ? "tablet"
             : os === "android" || os === "ios" ? "smartphone" : os === "tvos" ? "tv" : "computer"
    }

    // ── drawing ─────────────────────────────────────────────────────────
    visible: shown

    // a tap outside closes this panel only (back to the quick settings)
    MouseArea { anchors.fill: parent; enabled: tp.isOpen; onClicked: tp.close() }

    readonly property real e: Math.max(0, Math.min(1, t))   // no overshoot for colours / fades
    property real topY: toY      // the highest it may go
    readonly property real maxH: height - topY - 24
    property real targetH: Math.min(maxH, body.implicitHeight + 36)
    Behavior on targetH {
        enabled: tp.isOpen && !openAnim.running && !openEase.running
        SpringAnimation { spring: 3.2; damping: tp.square ? 0.9 : 0.3; mass: 1; epsilon: 0.5 }
    }

    Item {
        id: box
        x: tp.from.x + (tp.toX - tp.from.x) * tp.e
        y: tp.from.y + (tp.toY - tp.from.y) * (tp.square ? tp.t : tp.e)
        width: tp.from.width + (tp.toW - tp.from.width) * tp.e
        height: Math.max(8, tp.from.height + (tp.targetH - tp.from.height) * tp.t)
        readonly property real radius: tp.square ? tp.corner : Theme.r(tp.fromRadius + (Theme.r(40) - tp.fromRadius) * tp.e)

        HardShadow { off: 6; opacity: tp.e }
        RectangularShadow {
            visible: !Theme.neo && !tp.square
            anchors.fill: bg
            radius: box.radius
            blur: 24
            offset: Qt.vector2d(0, 6)
            color: Theme.qsShadow
            opacity: tp.e
        }
        Rectangle { id: bg; GlassEdge {} anchors.fill: parent; radius: box.radius; color: tp.square ? Theme.hue(Theme.slabTop, Theme.pick("#f2000000", Theme.white)) : Theme.qsPanel
                    border { width: tp.square ? Theme.line(1) : Theme.line(0); color: tp.square ? Theme.hue(Theme.hair, Theme.edge("transparent")) : Theme.ink } }
        Rectangle {             // the button's own colour, fading out as it grows
            anchors.fill: parent
            radius: box.radius
            color: tp.fromColor
            opacity: 1 - Math.min(1, tp.e * 2.2)
        }
        // block taps from reaching the dim layer below
        MouseArea { anchors.fill: parent }

        Item {
            anchors.fill: parent
            clip: true
            opacity: Math.max(0, Math.min(1, tp.square ? tp.e * 2 - 1 : (tp.e - 0.35) / 0.65))

            ColumnLayout {
                id: body
                x: 18; y: 18
                width: tp.toW - 36
                spacing: 12

                RowLayout {
                    id: header
                    Layout.fillWidth: true
                    Text {
                        Layout.fillWidth: true
                        text: "Tailscale"
                        color: Theme.qsInk
                        font { family: Theme.textFont; pixelSize: Theme.pad ? 26 : Theme.hue(17, 22); weight: Theme.pad ? Font.Bold : Theme.hue(Font.Normal, Font.DemiBold); capitalization: Theme.thin ? Font.AllUppercase : Font.MixedCase; letterSpacing: Theme.thin ? 3 : 0 }
                    }
                    Switch {
                        on: tp.up || Status.tailscaleConnecting
                        MouseArea {
                            anchors { fill: parent; margins: -10 }
                            onClicked: Status.setTailscale(!tp.up)
                        }
                    }
                }

                Text {
                    visible: !tp.up
                    Layout.fillWidth: true
                    Layout.topMargin: 6; Layout.bottomMargin: 6
                    text: Status.tailscaleConnecting ? "Conectando…" : "Tailscale está apagado"
                    color: Theme.qsInkVariant
                    font { family: Theme.textFont; pixelSize: 14 }
                }

                Flickable {
                    id: flick
                    visible: tp.up
                    Layout.fillWidth: true
                    readonly property real room: tp.maxH - 36 - header.implicitHeight - buttons.implicitHeight - 6
                                                 - 2 * body.spacing
                    Layout.preferredHeight: Math.max(66, Math.min(list.implicitHeight, room))
                    contentHeight: list.implicitHeight
                    interactive: contentHeight > height + 1
                    boundsBehavior: Flickable.StopAtBounds
                    clip: true

                    ColumnLayout {
                        id: list
                        width: flick.width
                        spacing: 8

                        // ── exit node ───────────────────────────────────
                        Section { text: "Exit node" }
                        Pill {
                            icon: "public"
                            title: "Ninguno"
                            hint: "Directo a internet"
                            chosen: tp.loaded && tp.exitId === ""
                            working: tp.busy === "none"
                            onClicked: tp.noExit()
                        }
                        Repeater {
                            model: ScriptModel { values: tp.exitNodes; objectProp: "id" }
                            delegate: Pill {
                                required property var modelData
                                icon: "vpn_lock"
                                title: modelData.name
                                hint: chosen ? (modelData.online ? "En uso: todo sale por aquí" : "En uso, pero está desconectado: sin internet")
                                    : modelData.online ? modelData.ip : tp.ago(modelData.seen)
                                dim: !modelData.online && !chosen
                                chosen: tp.exitId === modelData.id
                                working: tp.busy === modelData.id
                                onClicked: if (modelData.online) tp.useExit(modelData)
                            }
                        }
                        Note {
                            visible: tp.loaded && tp.exitNodes.length === 0
                            text: "Ningún dispositivo de tu red se ofrece como exit node."
                        }
                        SwitchPill {
                            visible: tp.exitId !== ""
                            icon: "lan"
                            title: "Acceso a la red local"
                            hint: "Wi‑Fi y cable USB, sin pasar por el exit node"
                            on: tp.lanAccess
                            working: tp.busy === "lan"
                            onClicked: tp.setLan(!tp.lanAccess)
                        }
                        SwitchPill {
                            icon: "cell_tower"
                            title: "Usar este móvil como exit node"
                            hint: !tp.offering ? "Los demás podrán salir a internet por él"
                                : tp.approved ? "Disponible para tus dispositivos"
                                : "Falta aprobarlo en la consola de Tailscale"
                            on: tp.offering
                            working: tp.busy === "offer"
                            onClicked: tp.setOffer(!tp.offering)
                        }
                        Note { visible: tp.error !== ""; color: Theme.qsError; text: tp.error }

                        // ── devices ─────────────────────────────────────
                        Section {
                            Layout.topMargin: 8
                            text: "Dispositivos · " + tp.devices.filter(d => d.online).length + " de " + tp.devices.length + " en línea"
                        }
                        Repeater {
                            model: ScriptModel { values: tp.devices; objectProp: "id" }
                            delegate: Pill {
                                required property var modelData
                                icon: tp.osIcon(modelData)
                                title: modelData.name
                                hint: tp.copied === modelData.id ? "Dirección copiada"
                                    : (modelData.self ? "Este móvil · " : "") + modelData.ip
                                      + (modelData.online ? "" : " · " + tp.ago(modelData.seen))
                                dim: !modelData.online
                                dot: modelData.online
                                tag: modelData.id === tp.exitId ? "EXIT" : ""
                                onClicked: tp.copy(modelData)
                            }
                        }
                    }
                }

                // ── back to the quick settings ──────────────────────────
                RowLayout {
                    id: buttons
                    Layout.fillWidth: true
                    Layout.topMargin: 6
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 56
                        radius: tp.rad(24)
                        border { width: Theme.hue(1, Theme.line(0)); color: Theme.hue(Theme.hair, Theme.ink) }
                        color: backTap.pressed ? Theme.qsPlainPress : Theme.qsPlain
                        Icon { anchors.centerIn: parent; text: "arrow_back"; font.pixelSize: 28; color: Theme.qsPlainInk }
                        MouseArea { id: backTap; anchors.fill: parent; onClicked: tp.close() }
                    }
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
    component Note: Text {
        Layout.fillWidth: true
        Layout.leftMargin: 4
        wrapMode: Text.WordWrap
        color: Theme.qsInkVariant
        font { family: Theme.textFont; pixelSize: 13 }
    }
    component Switch: Rectangle {
        id: sw
        property bool on: false
        implicitWidth: Theme.pad ? 56 : 52; implicitHeight: 30; radius: tp.rad(15)
        color: on ? Theme.qsMint : Theme.qsOff
        border.width: Theme.pad ? 0 : Theme.line(1)
        border.color: Theme.edge(on ? Theme.qsMint : Theme.qsHairline)
        Behavior on color { ColorAnimation { duration: 160 } }
        Rectangle {
            width: Theme.pad ? 34 : 22; height: Theme.pad ? 26 : 22; radius: tp.rad(height / 2)
            y: Theme.pad ? 2 : 4
            x: sw.on ? parent.width - width - y : y
            color: Theme.pad ? "#ffffff" : sw.on ? Theme.qsMintInk : Theme.qsOffInk
            Behavior on x { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
        }
    }

    component Pill: Rectangle {
        id: pill
        property string icon
        property string title
        property string hint
        property string tag: ""
        property bool chosen: false     // white
        property bool working: false    // a change on its way
        property bool dim: false
        property bool dot: false        // online
        default property alias extra: side.data
        signal clicked()
        readonly property color ink: chosen ? Theme.qsWhiteInk : Theme.qsRowInk
        Layout.fillWidth: true
        implicitHeight: 58
        radius: tp.rad(29)
        border { width: Theme.hue(1, Theme.line(0)); color: Theme.hue(Theme.hair, Theme.ink) }
        color: chosen ? (tap.pressed ? Theme.qsWhitePress : Theme.qsWhite) : tap.pressed ? Theme.qsRowPress : Theme.qsRow
        Behavior on color { ColorAnimation { duration: 120 } }

        MouseArea { id: tap; anchors.fill: parent; onClicked: pill.clicked() }
        RowLayout {
            anchors { fill: parent; leftMargin: 18; rightMargin: 18 }
            spacing: 14
            opacity: pill.dim ? 0.5 : 1
            Icon { text: pill.icon; font.pixelSize: 24; color: pill.ink }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1
                Text {
                    Layout.fillWidth: true
                    text: pill.title
                    elide: Text.ElideRight
                    color: pill.ink
                    font { family: Theme.textFont; pixelSize: 15; weight: Font.Medium }
                }
                Text {
                    Layout.fillWidth: true
                    visible: text !== ""
                    text: pill.hint
                    elide: Text.ElideRight
                    color: Qt.alpha(pill.ink, 0.6)
                    font { family: Theme.textFont; pixelSize: 12 }
                }
            }
            Text {
                visible: pill.tag !== ""
                text: pill.tag
                color: Theme.qsMintText
                font { family: Theme.textFont; pixelSize: 12; weight: Font.DemiBold }
            }
            Icon {
                visible: pill.chosen && !pill.working
                text: "check"; font.pixelSize: 24; color: pill.ink
            }
            Icon {
                visible: pill.working
                text: "progress_activity"; font.pixelSize: 22
                color: pill.chosen ? pill.ink : Theme.qsMintText
                RotationAnimation on rotation {
                    running: tp.isOpen && pill.working
                    from: 0; to: 360; duration: 900; loops: Animation.Infinite
                }
            }
            Rectangle { visible: pill.dot; implicitWidth: 8; implicitHeight: 8; radius: tp.rad(4); color: Theme.qsMint }
            Row { id: side; visible: children.length > 0 }
        }
    }
    component SwitchPill: Pill {
        id: sp
        property bool on: false
        Switch { on: sp.on }
    }
}
