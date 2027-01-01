// The phone's settings, opened from the quick settings (QuickPanelCard.qml,
// QuickPanel.qml): the button grows into this panel (the Wi-Fi panel's spring).
//
// A home page with the categories, in groups, as Android's; a page for each,
// and Hyprland's own options in one of them, with pages of their own: up to
// three levels. The white arrow at the bottom and the back gesture go up one.
// Nothing is done here: each row uses what the shell already has (Status,
// Sounds, ChargeLimit, Updates...); Wi-Fi, Bluetooth, Tailscale and the
// profile open their panels over this one (signal ask).
//
// In the style of Dank Material Shell's settings window when it is narrow
// (https://github.com/AvengeMedia/DankMaterialShell, MIT; its look and
// sizes, drawn again here): Material 3 expressive, tonal surfaces, lists of
// rows joined in groups. Its colours: neutral greys, white buttons, the
// shell's mint for sliders and switches; Roboto.
//
// Hyprland's options apply at once and are kept (HyprSettings.qml). The quick
// settings hide the windows behind a still picture, so the pages about their
// looks begin with a small preview.
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import QtQuick
import QtQuick.Effects
import QtQuick.Layouts

Item {
    id: hp
    readonly property Item boxItem: box
    readonly property rect goal: Qt.rect(toX, toY, toW, Math.min(toBottom - 8, targetH))     // where it ends up
    anchors.fill: parent

    // where it ends up (set by QuickPanel): left edge, width, lower side (the
    // last row: it grows upwards, as GrowPanel.qml) and how high it may reach
    signal ask(string what, Item from)     // wifi, bt, tailscale, profile, wallpapers, updates
    property real cover: 0          // 0..1: another panel is open over this one
    property var facts: []          // what fastfetch says, [{ k, v }]  (FetchPanel.qml)

    property real toX: 0
    property real toW: 300
    property real toBottom: 600
    property real topLimit: 80
    // the "tarjeta" theme: it hangs from toY downwards, square, eased with a bounce
    property bool square: false
    property real toY: 80
    property real corner: 6
    function rad(n) { return Theme.flat ? 0 : square ? Theme.glass ? Math.min(n, Theme.mango ? 24 : 26) : Math.min(n, 6) : Theme.r(n) }

    // ── the style ───────────────────────────────────────────────────────
    QtObject {
        id: m3
        readonly property color primary:       Theme.qsMint
        readonly property color primaryInk:     "#000000"
        readonly property color secondary:     Theme.hue("transparent", Theme.win("#2effffff", Theme.pick("#3a3a3c", "#ffffff")))    // unselected buttons, slider tracks
        readonly property color secondaryInk:   Theme.win("#ffffff", Theme.pick("#ffffff", "#000000"))
        readonly property color surface:       Theme.win("#f2000000", Theme.pick("#0c0c0d", Theme.qsPanel))
        readonly property color row:           Theme.hue("transparent", Theme.win("#1fffffff", Theme.pick("#1c1c1e", "#ffffff")))
        readonly property color rowPressed:    Theme.hue("#29ffffff", Theme.win("#47ffffff", Theme.pick("#2c2c2e", Theme.mint)))
        readonly property color track:         Theme.hue("transparent", Theme.win("#33ffffff", Theme.pick("#2c2c2e", "#ffffff")))    // a switch that is off
        readonly property color text:          Theme.win("#ffffff", Theme.pick("#ffffff", "#000000"))
        readonly property color textDim:       Theme.win("#b4b4ba", Theme.pick("#a6a6ab", Theme.qsMuted))
        readonly property color outline:       Theme.win("#8e8e93", Theme.pick("#8e8e93", "#000000"))
        readonly property color badge:         Theme.hue("transparent", Theme.win("#2effffff", Theme.pick("#3a3a3c", Theme.qsAction)))      // round icons
        readonly property color slide:         Theme.hue(Theme.pad ? Theme.sky : Theme.orange, Theme.win("#00ffb7", Theme.pick(Theme.qsMint, Theme.qsAccent)))
        readonly property color primaryText:   Theme.qsMintText
        readonly property int outer: hp.rad(Theme.pad ? 26 : 24)     // corners of a group, and between its rows
        readonly property int inner: Theme.pad ? 0 : hp.rad(8)
        readonly property int gap: Theme.pad ? 0 : Theme.pick(4, -3)      // neo: the rows share their black line
        readonly property var spatial: [0.42, 1.67, 0.21, 0.9, 1, 1]     // a little bounce
        readonly property var effects: [0.34, 0.8, 0.34, 1, 1, 1]
        readonly property string font: Theme.font
    }
    component Spatial: NumberAnimation { duration: 350; easing.type: Easing.BezierSpline; easing.bezierCurve: m3.spatial }
    component Fade: ColorAnimation { duration: 200; easing.type: Easing.BezierSpline; easing.bezierCurve: m3.effects }

    // ── the pages ───────────────────────────────────────────────────────
    readonly property var pages: ({
        home:      { title: "Ajustes",               icon: "settings",       page: homePage },
        net:       { title: "Red e internet",        icon: "wifi",           page: netPage },
        devices:   { title: "Dispositivos",          icon: "devices",        page: devicesPage },
        screen:    { title: "Pantalla",              icon: "brightness_6",   page: screenPage },
        sound:     { title: "Sonido",                icon: "volume_up",      page: soundPage },
        style:     { title: "Fondo y tema",          icon: "palette",        page: themePage },
        battery:   { title: "Batería",               icon: "battery_full",   page: batteryPage },
        storage:   { title: "Almacenamiento",        icon: "hard_drive",     page: storagePage },
        security:  { title: "Seguridad",             icon: "lock",           page: securityPage },
        updates:   { title: "Actualizaciones",       icon: "system_update",  page: updatesPage },
        about:     { title: "Información del teléfono", icon: "info",        page: aboutPage },
        hyprland:  { title: "Hyprland",              icon: "",               page: hyprPage },
        windows:   { title: "Ventanas",       hint: "Distribución, espacios y esquinas",     icon: "view_column",  parent: "hyprland", page: windowsPage },
        border:    { title: "Borde",          hint: "Grosor y color",                        icon: "border_style", parent: "hyprland", page: borderPage },
        effects:   { title: "Efectos",        hint: "Animaciones, desenfoque, opacidad",     icon: "animation",    parent: "hyprland", page: effectsPage },
        overview:  { title: "Vista general",  hint: "Tamaño, espacio y fondo",               icon: "overview_key", parent: "hyprland", page: overviewPage },
        input:     { title: "Teclado y ratón", hint: "Los que conectes por USB o Bluetooth", icon: "keyboard",     parent: "hyprland", page: inputPage },
    })
    // each page's icon, as the quick settings' buttons: white what connects,
    // mint what is the phone's own, dark what is off or only tells
    function kindOf(key) {
        switch (key) {
        case "net":      return Status.wifiPowered || Status.dataOn ? "white" : "dark"
        case "devices":  return Status.btOn ? "white" : "dark"
        case "sound":    return Silence.on ? "dark" : "mint"
        case "screen": case "battery": case "style": return "mint"
        case "updates":  return Updates.count > 0 ? "mint" : "dark"
        case "security": case "storage": case "hyprland": return "white"
        }
        return "dark"
    }
    Component { id: wifiGlyph; Lined { line: !Status.wifiPowered ? "wifi_off" : ["signal_wifi_0_bar", "wifi_1_bar", "wifi_2_bar", "wifi"][Status.wifiBars()]; WifiIcon { implicitWidth: 40; implicitHeight: 40; powered: Status.wifiPowered; bars: Status.wifiBars(); color: parent ? parent.ink : "white" } } }
    Component { id: cellGlyph; Lined { line: Status.cellOn ? "signal_cellular_alt" : "signal_disconnected"; CellIcon { implicitWidth: 40; implicitHeight: 40; powered: Status.cellOn; bars: Status.cellBars(); color: parent ? parent.ink : "white" } } }
    Component { id: btGlyph; Lined { line: Status.btOn ? "bluetooth" : "bluetooth_disabled"; BtIcon { implicitWidth: 40; implicitHeight: 40; powered: Status.btOn; color: parent ? parent.ink : "white" } } }
    Component { id: tsGlyph; TailscaleIcon { dot: 9; gap: 5; connecting: Status.tailscaleConnecting; color: parent ? parent.ink : "white" } }
    Component { id: micGlyph; Lined { line: Status.micMuted ? "mic_off" : "mic"; MicIcon { implicitWidth: 40; implicitHeight: 40; powered: !Status.micMuted; color: parent ? parent.ink : "white" } } }
    Component { id: cupGlyph; Lined { line: "coffee"; CupIcon { implicitWidth: 40; implicitHeight: 40; powered: KeepAwake.on; color: parent ? parent.ink : "white" } } }
    Component { id: turnGlyph; Lined { line: Status.rotationLocked ? "screen_lock_rotation" : "screen_rotation"; RotateIcon { implicitWidth: 40; implicitHeight: 40; powered: !Status.rotationLocked; color: parent ? parent.ink : "white" } } }
    readonly property var glyphs: ({ net: wifiGlyph, devices: btGlyph })
    signal entering(int lvl)        // the rows of that level come in one by one (Rise.qml)
    // the way to the page shown: one key for each level. The keys past `level`
    // stay, so what goes away is still drawn while it does
    property var keys: ["home", "net", "windows"]
    property int level: 0
    readonly property string current: keys[level]
    property real depth: level      // 0 home .. 2 (Material's shared axis)
    Behavior on depth { enabled: hp.isOpen; NumberAnimation { duration: 320; easing.type: Easing.BezierSpline
                                                              easing.bezierCurve: [0.2, 0, 0, 1, 1, 1] } }
    function showPage(key) {
        const p = pages[key]
        if (!p) return
        armed = false; editing = ""
        if (key === "home") { level = 0; return }
        keys = p.parent ? ["home", p.parent, key] : ["home", key, keys[2]]
        level = p.parent ? 2 : 1
        entering(level)
        ;(p.parent ? level2 : level1).contentY = 0
        if (key === "storage" || key === "battery" || key === "security") probe.running = true
    }
    // the arrow at the bottom and the back gesture
    function back() { armed = false; editing = ""; if (level > 0) level--; else close() }

    // ── what the shell does not have yet: asked for as it opens ─────────
    property var disk: null         // bytes: { size, used, free, photos, videos, downloads, music, packages }
    property var cell: null         // the battery: { temp, cycles, full, design }
    property int fingers: -1        // fingerprints kept; -1 = not known
    Process {
        id: probe
        command: ["sh", "-c",
            'cd /sys/class/power_supply/qcom-battmgr-bat && echo "cell $(cat temp) $(cat cycle_count) $(cat charge_full) $(cat charge_full_design)"; '
            + 'echo "disk $(df -B1 --output=size,used,avail / | tail -n 1)"; '
            + 'echo "fp $(timeout 3 nx769j-fp status 2>/dev/null)"; '
            + 'for d in photos=PICTURES videos=VIDEOS downloads=DOWNLOAD music=MUSIC; do p=$(xdg-user-dir ${d#*=}); '
            + '[ "$p" = "$HOME" ] || echo "dir ${d%%=*} $(du -xsk "$p" 2>/dev/null | cut -f1)"; done; '
            + 'echo "dir packages $(du -xsk /var/cache/pacman/pkg 2>/dev/null | cut -f1)"']
        stdout: StdioCollector {
            onStreamFinished: {
                const d = {}
                for (const line of text.split("\n")) {
                    const f = line.trim().split(/\s+/)
                    if (f[0] === "cell" && f.length === 5) hp.cell = { temp: f[1] / 10, cycles: +f[2], full: f[3] / 1000, design: f[4] / 1000 }
                    else if (f[0] === "disk" && f.length === 4) { d.size = +f[1]; d.used = +f[2]; d.free = +f[3] }
                    else if (f[0] === "dir" && f.length === 3) d[f[1]] = f[2] * 1024
                    else if (f[0] === "fp") { const m = line.match(/fingers=(\d+)/); hp.fingers = m ? +m[1] : -1 }
                }
                if (d.size) hp.disk = d
            }
        }
    }
    function size(b) {
        const g = b / 1073741824
        return (g >= 10 ? Math.round(g) + " GB" : g >= 1 ? g.toFixed(1) + " GB" : Math.round(b / 1048576) + " MB").replace(".", ",")
    }
    function ssid(s) { return s.replace(/\\x20/g, " ").trim() }      // iwd writes a space at its end so
    function lasts(s) {
        const m = Math.round(s / 60), h = Math.floor(m / 60)
        return h > 0 ? h + " h " + m % 60 + " min" : m + " min"
    }
    // the line under each category: how things are now
    function hintOf(key) {
        switch (key) {
        case "net":      return Status.wifi ? ssid(Status.wifi.ssid) : Status.wifiPowered ? "Sin conectar a una Wi‑Fi" : Status.dataOn ? "Datos móviles" : "Wi‑Fi apagado"
        case "devices":  return Status.btDevice ? Status.btDevice.name : Status.btOn ? "Bluetooth activado" : "Bluetooth apagado"
        case "screen":   return "Brillo al " + Math.round(Status.brightness * 100) + " % · " + Math.round(HyprSettings.num("hz", 120)) + " Hz"
        case "sound":    return Silence.on ? "En silencio por el interruptor lateral" : "Multimedia al " + Math.round(Sounds.level("media") * 100) + " %"
        case "style":    return Theme.name === "neo" ? "Neobrutalista" : Theme.side ? "Noctara" : Theme.name === "tarjeta" ? "Tarjetas" : "Negro"
        case "battery":  return Status.batteryPct + " %" + (Status.charging ? " · cargando" : "")
        case "storage":  return disk ? size(disk.used) + " usados de " + size(disk.size) : "Espacio usado y libre"
        case "security": return fingers > 0 ? "Bloqueo y " + (fingers === 1 ? "1 huella" : fingers + " huellas") : "Bloqueo del teléfono"
        case "updates":  return Updates.count > 0 ? Updates.title(Updates.count) : "Nada por actualizar"
        case "about":    return fact("Host") || "Modelo, sistema y núcleo"
        case "hyprland": return "Ventanas, bordes, efectos y vista general"
        }
        return pages[key].hint ?? ""
    }
    function fact(k) { const r = facts.find(r => r.k === k); return r ? r.v : "" }

    // ── open / close: t 0 (the button) .. 1 (the panel) ─────────────────
    property real t: 0
    property bool isOpen: false
    readonly property bool shown: t > 0.001
    property rect from: Qt.rect(0, 0, 0, 0)
    property real fromRadius: 20
    property color fromColor: Theme.qsWhite
    property bool armed: false      // "Restablecer" waiting for the second tap
    Timer { id: disarm; interval: 3000; onTriggered: hp.armed = false }

    function openFrom(tile) {
        from = tile.mapToItem(hp, 0, 0, tile.width, tile.height)
        fromRadius = tile.radius
        fromColor = tile.bg
        armed = false
        level = 0
        editing = ""
        level0.contentY = 0
        isOpen = true
        entering(0)
        if (!probe.running) probe.running = true
        HyprSettings.refresh()
        closeAnim.stop(); (square ? openEase : openAnim).restart()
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
    SpringAnimation { id: openAnim; target: hp; property: "t"; to: 1
                      spring: 3.2; damping: 0.3; mass: 1; epsilon: 0.002 }
    NumberAnimation { id: closeAnim; target: hp; property: "t"; to: 0
                      duration: hp.square ? 420 : Theme.animShrink
                      easing.type: hp.square ? Easing.InBack : Easing.OutCubic
                      easing.overshoot: 1.2 }
    NumberAnimation { id: openEase; target: hp; property: "t"; to: 1
                      duration: 420; easing.type: Easing.OutBack; easing.overshoot: 1.2 }

    // border colours, aarrggbb; the first is Hyprland's default, the last none
    readonly property var activeBorders: [["ee33ccff", "ee00ff99"], ["ff00ffb7"], ["ffffffff"], ["ff000000"]]
    readonly property var inactiveBorders: [["aa595959"], ["ff00ffb7"], ["ffffffff"], ["ff000000"]]
    readonly property var noBorder: ["00000000"]
    property string editing: ""     // the border option whose hex keypad is open
    // the colours in use, without the angle (Hyprland drops leading zeros)
    function borderOf(option) {
        return String(HyprSettings.values[option] ?? "").split(" ")
            .filter(c => /^[0-9a-f]{1,8}$/i.test(c)).map(c => c.toLowerCase().padStart(8, "0"))
    }

    // ── drawing ─────────────────────────────────────────────────────────
    visible: shown

    // a tap outside closes this panel only (back to the quick settings)
    MouseArea { anchors.fill: parent; enabled: hp.shown && hp.cover === 0; onClicked: hp.close() }
    Rectangle { anchors.fill: parent; color: "#000000"; opacity: hp.square ? 0 : 0.45 * hp.e }

    readonly property real e: Math.max(0, Math.min(1, t))   // no overshoot for colours / fades
    readonly property real maxH: toBottom - topLimit
    // as tall as the home page, or as the open one; they scroll past maxH
    readonly property real pad: 16
    readonly property real frameH: topBar.height + bottomBar.height + 2 * pad + 24
    function levelH(i) { return (i === 0 ? level0 : i === 1 ? level1 : level2).fullH + frameH }
    readonly property real targetH: {
        const i = Math.floor(depth), a = Math.min(maxH, levelH(i))
        return depth === i ? a : a + (Math.min(maxH, levelH(i + 1)) - a) * (depth - i)
    }

    Item {
        id: box
        opacity: 1 - Math.min(1, hp.cover * 1.6)
        x: hp.from.x + (hp.toX - hp.from.x) * hp.e
        y: hp.square ? hp.from.y + (hp.toY - hp.from.y) * hp.t : hp.toBottom - height       // the bounce goes up only
        width: hp.from.width + (hp.toW - hp.from.width) * hp.e
        height: Math.min(hp.toBottom - 8, Math.max(8, hp.from.height + (hp.targetH - hp.from.height) * hp.t))
        readonly property real radius: hp.square ? hp.corner : hp.fromRadius + (Theme.r(32) - hp.fromRadius) * hp.e

        HardShadow { off: 6; opacity: hp.e }
        RectangularShadow {
            visible: !Theme.neo && !hp.square
            anchors.fill: bg
            radius: box.radius
            blur: 24
            offset: Qt.vector2d(0, 6)
            color: Theme.qsShadow
            opacity: hp.e
        }
        Rectangle { id: bg; GlassEdge {} anchors.fill: parent; radius: box.radius; color: hp.square ? Theme.hue(Theme.slabTop, Theme.pick("#f2000000", Theme.white)) : m3.surface
                    border { width: hp.square ? Theme.line(1) : Theme.line(1); color: hp.square ? Theme.hue(Theme.hair, Theme.edge("transparent")) : Theme.edge("#333333") } }
        Rectangle {             // the button's own colour, fading out as it grows
            anchors.fill: parent
            radius: box.radius
            color: hp.fromColor
            opacity: 1 - Math.min(1, hp.e * 2.2)
        }
        // block taps from reaching the dim layer below
        MouseArea { anchors.fill: parent }

        Item {
            id: content
            anchors.fill: parent
            clip: true
            opacity: Math.max(0, Math.min(1, (hp.e - 0.35) / 0.65))
            readonly property real topY: hp.square ? 0 : height - hp.targetH      // it stays put while the panel uncovers it
            readonly property real innerW: hp.toW - 2 * hp.pad
            readonly property real midY: topBar.y + topBar.height + 12
            readonly property real midH: Math.max(0, hp.targetH - hp.frameH)

            // ── title ───────────────────────────────────────────────────
            Item {
                id: topBar
                x: hp.pad; y: content.topY + hp.pad
                width: content.innerW; height: 48

                Badge {
                    id: lead
                    readonly property string key: hp.current
                    kind: hp.kindOf(key)
                    glyph: hp.glyphs[key] ?? null
                    icon: glyph ? "" : hp.pages[key].icon
                    nerd: glyph || icon ? "" : "\u{F359}"       // Hyprland's own is not in Material Symbols
                    size: 48
                    anchors.verticalCenter: parent.verticalCenter
                    // a new page: it pops up again
                    onKeyChanged: leadRise.restart()
                    Rise { id: leadRise; item: lead; wait: 40 }
                    Connections { target: hp; function onEntering(l) { if (l === 0) leadRise.restart() } }
                }
                Item {
                    anchors { left: lead.right; leftMargin: 14; right: parent.right; top: parent.top; bottom: parent.bottom }
                    Repeater {
                        model: 3
                        Title {
                            required property int index
                            readonly property real off: index - hp.depth
                            width: parent.width
                            elide: Text.ElideRight
                            text: hp.pages[hp.keys[index]].title
                            x: 24 * Math.max(-1, Math.min(1, off))
                            opacity: Math.max(0, 1 - 2 * Math.abs(off))
                        }
                    }
                }
            }

            Level { id: level0; index: 0 }
            Level { id: level1; index: 1 }
            Level { id: level2; index: 2 }

            // ── bottom ──────────────────────────────────────────────────
            RowLayout {
                id: bottomBar
                x: hp.pad; y: content.height - hp.pad - height
                width: content.innerW; height: 52
                spacing: 8
                PillButton {
                    visible: hp.keys[1] === "hyprland" && hp.level > 0      // only these can be put back
                    icon: "restart_alt"
                    label: hp.armed ? "¿Seguro?" : "Restablecer"
                    filled: hp.armed
                    enabled: HyprSettings.changed
                    onClicked: {
                        if (!hp.armed) { hp.armed = true; disarm.restart(); return }
                        hp.armed = false
                        HyprSettings.reset()
                    }
                }
                PillButton { icon: "arrow_back"; white: true; onClicked: hp.back() }     // page -> menu -> quick settings
            }
        }
    }

    // ── what is on each page ────────────────────────────────────────────
    component Page: ColumnLayout { width: parent ? parent.width : 0; spacing: 0 }
    component Gap: Item { implicitHeight: 12 }
    component Level: Flickable {
        id: lv
        property int index: 0
        readonly property real off: index - hp.depth
        readonly property real fullH: loader.implicitHeight
        x: hp.pad + 30 * Math.max(-1, Math.min(1, off)); y: content.midY
        width: content.innerW; height: content.midH
        opacity: Math.max(0, 1 - 2 * Math.abs(off))
        visible: opacity > 0
        enabled: hp.level === index
        contentHeight: fullH
        interactive: contentHeight > height + 1
        boundsBehavior: Flickable.StopAtBounds
        clip: true
        Loader {
            id: loader
            readonly property int lvl: lv.index
            width: lv.width
            sourceComponent: hp.pages[hp.keys[lv.index]].page
        }
    }
    component PageRow: NavRow {
        title: hp.pages[key].title
        hint: hp.hintOf(key)
        onClicked: hp.showPage(key)
    }

    Component { id: homePage; Page {
        Group {
            NavRow {
                id: me
                title: Profile.shownName; hint: "Tu perfil"
                photo: true
                onClicked: hp.ask("profile", me)
            }
        }
        Gap {}
        Group { PageRow { key: "net" } PageRow { key: "devices" } }
        Gap {}
        Group { PageRow { key: "screen" } PageRow { key: "sound" } PageRow { key: "style" } PageRow { key: "hyprland" } }
        Gap {}
        Group { PageRow { key: "battery" } PageRow { key: "storage" } PageRow { key: "security" } }
        Gap {}
        Group { PageRow { key: "updates" } PageRow { key: "about" } }
    } }
    Component { id: hyprPage; Page {
        Group { PageRow { key: "windows" } PageRow { key: "border" } PageRow { key: "effects" } PageRow { key: "overview" } PageRow { key: "input" } }
    } }
    Component { id: netPage; Page {
        Group {
            SwitchRow {
                id: wifiRow
                title: "Wi‑Fi"
                glyph: wifiGlyph; kind: "white"
                hint: !on ? "Apagado" : Status.wifi ? hp.ssid(Status.wifi.ssid) : "Sin conectar"
                on: Status.wifiPowered
                more: true
                onToggled: v => Status.setWifi(v)
                onOpened: hp.ask("wifi", wifiRow)
            }
            SwitchRow {
                visible: Status.dataSwitch
                title: "Datos móviles"
                glyph: cellGlyph; kind: "white"
                hint: Status.cell && Status.cell.operator ? Status.cell.operator + (Status.cell.tech ? " · " + String(Status.cell.tech).toUpperCase() : "") : "Cuando no hay Wi‑Fi"
                on: Status.dataOn
                onToggled: v => Status.setData(v)
            }
        }
        Section { visible: Status.tailscaleInstalled; text: "Red privada" }
        Group {
            visible: Status.tailscaleInstalled
            SwitchRow {
                id: tsRow
                title: "Tailscale"
                glyph: tsGlyph
                hint: Status.tailscaleConnecting ? "Conectando…" : on ? "Conectado" : "Desconectado"
                on: Status.tailscaleUp || Status.tailscaleConnecting
                more: true
                onToggled: v => Status.setTailscale(v)
                onOpened: hp.ask("tailscale", tsRow)
            }
        }
        Item { implicitHeight: 1 }
    } }
    Component { id: devicesPage; Page {
        Group {
            SwitchRow {
                id: btRow
                title: "Bluetooth"
                glyph: btGlyph; kind: "white"
                hint: !on ? "Apagado" : Status.btDevice ? Status.btDevice.name : "Sin dispositivos conectados"
                on: Status.btOn
                more: true
                onToggled: v => Status.setBluetooth(v)
                onOpened: hp.ask("bt", btRow)
            }
        }
        Section { text: "Cable USB" }
        Group {
            NavRow {
                id: usbRow
                property bool copied: false
                Timer { id: copiedOff; interval: 2000; onTriggered: usbRow.copied = false }
                icon: "usb"; kind: Status.usbLinked ? "mint" : "dark"; title: Status.usbLinked ? "Conectado a un ordenador" : "Sin conectar a un ordenador"
                hint: copied ? "Copiada" : Status.usbLinked ? "Toca para copiar la orden de SSH" : "Con el cable, el teléfono se abre por SSH"
                enabled: Status.usbLinked
                plain: true
                onClicked: { Status.copyUsbSsh(); copied = true; copiedOff.restart() }
            }
        }
    } }
    Component { id: soundPage; Page {
        Section { text: "Volumen" }
        Group {
            VolumeRow { title: "Multimedia"; what: "media"; icon: "music_note" }
            VolumeRow { title: "Llamadas"; what: "call"; icon: "call"; kind: "white" }
            VolumeRow { title: "Tono de llamada"; what: "ring"; icon: "ring_volume"; kind: "white" }
            VolumeRow { title: "Avisos"; what: "notif"; icon: "notifications"; kind: "white" }
            VolumeRow { title: "Alarma"; what: "alarm"; icon: "alarm"; kind: "white" }
        }
        Section { text: "Silencio y micrófono" }
        Group {
            InfoRow { icon: Silence.on ? "notifications_off" : "notifications_active"; kind: Silence.on ? "dark" : "mint"; title: "Interruptor lateral"; hint: Silence.on ? "En silencio: llamadas y avisos no suenan" : "Con sonido" }
            SwitchRow {
                visible: Status.source !== null
                glyph: micGlyph
                title: "Micrófono"; hint: on ? "Las apps pueden oír" : "Silenciado para todas las apps"
                on: !Status.micMuted
                onToggled: v => Status.setMicMuted(!v)
            }
        }
    } }
    Component { id: batteryPage; Page {
        Group {
            Row_ {
                implicitHeight: 126
                Text {
                    x: 20; y: 14
                    text: Status.batteryPct + " %"
                    color: m3.text
                    font { family: m3.font; pixelSize: 38; weight: Font.Medium }
                }
                Text {
                    anchors { right: parent.right; rightMargin: 20 }
                    y: 34
                    readonly property var b: Status.battery
                    text: !b ? "" : b.state === UPowerDeviceState.FullyCharged ? "Cargada"
                        : Status.charging ? (b.timeToFull > 0 ? "Llena en " + hp.lasts(b.timeToFull) : "Cargando")
                        : b.timeToEmpty > 0 ? "Quedan " + hp.lasts(b.timeToEmpty) : ""
                    color: m3.textDim
                    font { family: m3.font; pixelSize: 15 }
                }
                Bar { frac: Status.batteryPct / 100 }
            }
        }
        Section { text: "Carga" }
        Group {
            SwitchRow {
                icon: "battery_charging_80"
                title: "Cargar solo hasta el 80 %"; hint: "Cuida la batería si pasa mucho tiempo enchufado"
                on: ChargeLimit.on
                onToggled: v => ChargeLimit.set(v)
            }
        }
        Section { text: "Estado" }
        Group {
            InfoRow {
                icon: "bolt"
                title: Status.charging ? "Entra" : "Consumo"
                value: Status.battery ? Math.abs(Status.battery.changeRate).toFixed(1).replace(".", ",") + " W" : ""
            }
            InfoRow { visible: hp.cell !== null; icon: "thermostat"; title: "Temperatura"; value: hp.cell ? hp.cell.temp.toFixed(1).replace(".", ",") + " °C" : "" }
            InfoRow { visible: hp.cell !== null; icon: "battery_full"; title: "Capacidad"
                      hint: hp.cell ? Math.round(hp.cell.full) + " de " + Math.round(hp.cell.design) + " mAh de fábrica" : ""
                      value: hp.cell && hp.cell.design > 0 ? Math.round(100 * hp.cell.full / hp.cell.design) + " %" : "" }
            InfoRow { visible: hp.cell !== null; icon: "autorenew"; title: "Ciclos de carga"; value: hp.cell ? hp.cell.cycles : "" }
        }
    } }
    Component { id: storagePage; Page {
        Group {
            Row_ {
                implicitHeight: 126
                Text {
                    x: 20; y: 14
                    text: hp.disk ? hp.size(hp.disk.free) : "…"
                    color: m3.text
                    font { family: m3.font; pixelSize: 38; weight: Font.Medium }
                }
                Text {
                    anchors { right: parent.right; rightMargin: 20 }
                    y: 34
                    text: hp.disk ? "libres de " + hp.size(hp.disk.size) : ""
                    color: m3.textDim
                    font { family: m3.font; pixelSize: 15 }
                }
                Bar { frac: hp.disk ? hp.disk.used / hp.disk.size : 0 }
            }
        }
        Section { text: "Qué ocupa" }
        Group {
            Repeater {
                model: [["photos", "Imágenes", "image"], ["videos", "Vídeos", "movie"], ["downloads", "Descargas", "download"], ["music", "Música", "music_note"], ["packages", "Paquetes descargados", "deployed_code"]]
                InfoRow {
                    required property var modelData
                    title: modelData[1]
                    icon: modelData[2]
                    value: hp.disk && hp.disk[modelData[0]] !== undefined ? hp.size(hp.disk[modelData[0]]) : "…"
                }
            }
        }
    } }
    Component { id: securityPage; Page {
        Group {
            NavRow { icon: "lock"; kind: "white"; title: "Bloquear ahora"; hint: "Se abre con la huella o el PIN"; plain: true
                     onClicked: hp.ask("lock", null) }
            InfoRow { visible: hp.fingers >= 0; icon: "fingerprint"; title: "Huellas guardadas"; value: hp.fingers }
        }
    } }
    Component { id: updatesPage; Page {
        Group {
            NavRow {
                icon: "refresh"; kind: "white"; plain: true
                title: Updates.checking ? "Buscando…" : "Buscar ahora"
                enabled: !Updates.checking
                hint: Updates.error || (Updates.checked > 0 ? "Última vez: " + Qt.formatDateTime(new Date(Updates.checked * 1000), "d/M/yyyy, HH:mm") : "Aún no se ha buscado")
                onClicked: Updates.check(true)
            }
            NavRow {
                visible: Updates.count > 0
                icon: "download"; kind: "mint"; title: "Instalar"; hint: Updates.title(Updates.count)
                onClicked: hp.ask("updates", null)
            }
        }
        Section { visible: Updates.count > 0; text: "Paquetes" }
        Group {
            visible: Updates.count > 0
            Repeater {
                model: Updates.packages
                InfoRow { required property var modelData; title: modelData.name; hint: modelData.old + " → " + modelData.new }
            }
        }
    } }
    Component { id: aboutPage; Page {
        Group {
            Repeater {
                model: hp.facts
                InfoRow {
                    required property var modelData
                    title: ({ OS: "Sistema", Host: "Teléfono", Kernel: "Núcleo", Uptime: "Encendido desde hace", Packages: "Paquetes",
                              Shell: "Intérprete de órdenes", Display: "Pantalla", WM: "Escritorio", CPU: "Procesador", GPU: "Gráfica",
                              Memory: "Memoria", Swap: "Intercambio", Battery: "Batería", Locale: "Idioma del sistema" })[modelData.k]
                        ?? modelData.k.replace(/^Disk/, "Disco").replace(/^Display/, "Pantalla").replace(/^Local IP/, "Dirección local")
                    hint: modelData.v
                    wrap: true
                    icon: ({ OS: "deployed_code", Host: "smartphone", Kernel: "memory", Uptime: "schedule", Packages: "package_2",
                             Shell: "terminal", Display: "smartphone", WM: "select_window", CPU: "developer_board", GPU: "view_in_ar",
                             Memory: "memory_alt", Swap: "swap_horiz", Battery: "battery_full", Locale: "translate" })[modelData.k]
                        ?? (/^Disk/.test(modelData.k) ? "hard_drive" : "info")
                }
            }
        }
    } }

    Component { id: themePage; Page {
        spacing: 14
        Group {
            NavRow { icon: "wallpaper"; kind: "mint"; title: "Fondo de pantalla"; hint: "Elegir entre tus imágenes"
                     onClicked: hp.ask("wallpapers", null) }
        }
        ThemeChoice { key: "negro"; title: "Negro"; hint: "Negro OLED, con cian, naranja y blanco en el panel rápido" }
        ThemeChoice { key: "neo"; title: "Neobrutalista"; hint: "Esquinas cuadradas, sombras duras, cian, blanco y negro" }
        ThemeChoice { key: "noctara"; title: "Noctara"; hint: "Gris claro y azul, con detalles naranjas, sombras duras y una barra que se despliega con la flecha" }
        ThemeChoice { key: "tarjeta"; title: "Tarjetas"; hint: "Negro, con esquinas redondas y menta en el panel rápido" }
        Item { implicitHeight: 1 }
    } }
    Component { id: windowsPage; Page {
        Preview {}
        Section { text: "Distribución" }
        Group {
            ChoiceRow {
                title: "Colocación de las ventanas"
                option: "general.layout"
                choices: [{ v: "scrolling", t: "Columnas" }, { v: "dwindle", t: "Mosaico" }, { v: "master", t: "Maestra" }]
            }
            SliderRow {
                visible: HyprSettings.values["general.layout"] === "scrolling"
                title: "Ancho de columna"; option: "scrolling.column_width"
                min: 0.3; max: 1; step: 0.05; percent: true
            }
        }
        Section { text: "Espacio y forma" }
        Group {
            SliderRow { title: "Entre ventanas"; option: "general.gaps_in"; max: 20; unit: "px" }
            SliderRow { title: "Hasta el borde de la pantalla"; option: "general.gaps_out"; max: 40; unit: "px" }
            SliderRow { title: "Radio de las esquinas"; option: "decoration.rounding"; max: 50; unit: "px" }
        }
    } }
    Component { id: borderPage; Page {
        Preview {}
        Section { text: "Borde" }
        Group {
            SliderRow { title: "Grosor"; option: "general.border_size"; max: 8; unit: "px" }
            SwatchRow { title: "Color de la ventana activa"; option: "general.col.active_border"; presets: hp.activeBorders }
            SwatchRow { title: "Color de las inactivas"; option: "general.col.inactive_border"; presets: hp.inactiveBorders }
        }
    } }
    Component { id: effectsPage; Page {
        Preview {}
        Section { text: "Movimiento y profundidad" }
        Group {
            SwitchRow { icon: "animation"; title: "Animaciones"; hint: "Al abrir, cerrar y cambiar de ventana"; option: "animations.enabled" }
            SwitchRow { icon: "layers"; title: "Sombras"; hint: "Alrededor de las ventanas"; option: "decoration.shadow.enabled" }
        }
        Section { text: "Desenfoque" }
        Group {
            SwitchRow { id: blurRow; icon: "blur_on"; title: "Desenfoque"; hint: "Detrás de lo transparente"; option: "decoration.blur.enabled" }
            SliderRow { visible: blurRow.on; title: "Radio"; option: "decoration.blur.size"; min: 1; max: 12; unit: "px" }
            SliderRow { visible: blurRow.on; title: "Pasadas"; option: "decoration.blur.passes"; min: 1; max: 4 }
        }
        Section { text: "Opacidad" }
        Group {
            SliderRow { title: "Ventana activa"; option: "decoration.active_opacity"; min: 0.5; max: 1; step: 0.05; percent: true }
            SliderRow { title: "Las demás"; option: "decoration.inactive_opacity"; min: 0.5; max: 1; step: 0.05; percent: true }
        }
    } }
    Component { id: overviewPage; Page {
        Group {
            SliderRow { title: "Tamaño"; option: "plugin.scrolloverview.scale"; min: 0.3; max: 0.8; step: 0.05; percent: true }
            SliderRow { title: "Espacio entre escritorios"; option: "plugin.scrolloverview.workspace_gap"; max: 150; step: 5; unit: "px" }
            SwitchRow { icon: "blur_on"; title: "Fondo desenfocado"; option: "plugin.scrolloverview.blur" }
        }
    } }
    Component { id: screenPage; Page {
        Group {
            SliderRow {
                icon: "brightness_6"
                title: "Brillo"; min: 0.01; max: 1; step: 0.01; percent: true
                value: Status.brightness
                onMoved: v => Status.setBrightness(v)
            }
            ChoiceRow {
                title: "Frecuencia de refresco"; hint: "Más fluida, o más batería"
                current: HyprSettings.values.hz
                choices: [{ v: 60, t: "60 Hz" }, { v: 90, t: "90 Hz" }, { v: 120, t: "120 Hz" }]
                onPicked: v => HyprSettings.setHz(v)
            }
        }
        Gap {}
        Group {
            ChoiceRow {
                title: "Apagar la pantalla"
                hint: KeepAwake.on ? "Ahora no se apaga: está siempre encendida" : "Tras este tiempo sin tocarla; también se bloquea"
                current: ScreenTimeout.seconds
                choices: [{ v: 30, t: "30 s" }, { v: 60, t: "1 min" }, { v: 120, t: "2 min" }, { v: 300, t: "5 min" }, { v: 600, t: "10 min" }]
                onPicked: v => ScreenTimeout.set(v)
            }
            SwitchRow {
                glyph: cupGlyph
                title: "Pantalla siempre encendida"; hint: "No se apaga ni se bloquea sola"
                on: KeepAwake.on
                onToggled: v => KeepAwake.set(v)
            }
        }
        Gap {}
        Group {
            SwitchRow {
                glyph: turnGlyph
                title: "Girar la pantalla"; hint: on ? "Sigue la posición del teléfono" : "Siempre en vertical"
                on: !Status.rotationLocked
                onToggled: v => Status.setRotationLocked(!v)
            }
        }
    } }
    Component { id: inputPage; Page {
        Section { text: "Teclado" }
        Group {
            ChoiceRow { title: "Distribución de teclas"; option: "input.kb_layout"; choices: [{ v: "us", t: "Inglés" }, { v: "es", t: "Español" }] }
        }
        Section { text: "Puntero" }
        Group {
            SliderRow { title: "Velocidad"; option: "input.sensitivity"; min: -1; max: 1; step: 0.1 }
            SwitchRow { title: "Desplazamiento natural"; hint: "El contenido sigue a los dedos en el touchpad"; option: "input.touchpad.natural_scroll" }
        }
    } }

    // ── pieces ──────────────────────────────────────────────────────────
    component Title: Text {
        anchors.verticalCenter: parent.verticalCenter
        color: m3.text
        font { family: m3.font; pixelSize: Theme.pad ? 28 : Theme.hue(17, 26); weight: Theme.pad ? Font.Bold : Font.Medium; capitalization: Theme.thin ? Font.AllUppercase : Font.MixedCase; letterSpacing: Theme.thin ? 3 : 0 }
    }
    component Section: Text {
        Layout.leftMargin: 8
        Layout.topMargin: 16
        Layout.bottomMargin: 10
        color: Theme.pad ? m3.textDim : m3.primaryText
        font { family: m3.font; pixelSize: Theme.pad ? 15 : Theme.hue(12, 14); weight: Theme.pad ? Font.DemiBold : Font.Medium; capitalization: Theme.thin ? Font.AllUppercase : Font.MixedCase; letterSpacing: Theme.thin ? 2 : 0 }
    }

    // Rows joined in a block: big corners outside, small ones between them.
    component Group: ColumnLayout {
        id: grp
        Layout.fillWidth: true
        spacing: m3.gap
        // visible is false while the page is out of sight: then, unchanged
        readonly property var rows: {
            const l = []
            for (let i = 0; i < children.length; i++)
                if (children[i].isRow && children[i].visible) l.push(children[i])
            return l
        }
    }
    component Row_: Rectangle {
        id: row
        readonly property bool isRow: true
        property string title
        property string hint
        property bool pressed: false
        readonly property var mates: parent && parent.rows ? parent.rows : []
        readonly property bool first: mates.length === 0 || mates[0] === row
        readonly property bool last: mates.length === 0 || mates[mates.length - 1] === row
        readonly property color bg: color       // a panel can grow out of it
        Layout.fillWidth: true
        radius: m3.outer
        topLeftRadius: first || pressed && !Theme.pad ? m3.outer : m3.inner
        topRightRadius: topLeftRadius
        bottomLeftRadius: last || pressed && !Theme.pad ? m3.outer : m3.inner
        bottomRightRadius: bottomLeftRadius
        Behavior on topLeftRadius { Spatial {} }
        Behavior on bottomLeftRadius { Spatial {} }
        color: pressed ? m3.rowPressed : m3.row
        // coming in, one after another: a small slide up while it shows
        property real k: 1
        property real dim: 1
        opacity: dim * Math.max(0, Math.min(1, k))
        transform: Translate { y: 22 * (1 - row.k) }
        function place() {              // which one it is, from the top of its page
            const page = parent ? parent.parent : null
            let n = 0
            if (!page) return 0
            for (const g of page.children) {
                for (const r of g.children) {
                    if (r === row) return n
                    if (r.isRow) n++
                }
            }
            return n
        }
        Rise { id: rowRise; item: row }
        Connections {
            target: hp
            function onEntering(l) {
                const page = row.parent ? row.parent.parent : null
                if (!page || !page.parent || page.parent.lvl !== l) return
                rowRise.order = row.place()
                rowRise.restart()
            }
        }
        border { width: Theme.pad ? 0 : Theme.hue(1, Theme.line(0)); color: Theme.hue(Theme.hair, Theme.ink) }
        property real ruleAt: 20        // where the line over it begins: under the texts
        Rectangle { visible: Theme.pad && !row.first; x: row.ruleAt; width: parent.width - x; height: 1; color: Theme.hair }
        Behavior on color { Fade {} }
    }
    component Bar: Rectangle {
        id: bk
        property real frac: 0
        readonly property real k: parent ? parent.k : 1      // it fills as the row comes in
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 20; rightMargin: 20; bottomMargin: 20 }
        height: Theme.hue(6, 22); radius: hp.rad(11)
        color: Theme.hue("#3dffffff", m3.secondary)
        border { width: Theme.hue(1, Theme.line(0)); color: Theme.hue(Theme.hair, Theme.ink) }
        Rectangle { width: Math.max(parent.height, parent.width * Math.min(1, parent.frac) * Math.max(0, Math.min(1, bk.k))); height: parent.height; radius: parent.radius
                    color: m3.slide; border { width: Theme.hue(1, Theme.line(0)); color: Theme.hue(Theme.hair, Theme.ink) } }
    }
    // Nothing to touch: a name with its value at the right, or under it
    component InfoRow: Row_ {
        id: inf
        ruleAt: icon !== "" ? 70 : 20
        property var value: ""
        property bool wrap: false
        property string icon
        property string kind: "dark"
        implicitHeight: Math.max(icon !== "" ? 66 : 52, infTexts.implicitHeight + 24)
        Badge {
            visible: inf.icon !== ""
            anchors { left: parent.left; leftMargin: 14; verticalCenter: parent.verticalCenter }
            size: 42; icon: inf.icon; kind: inf.kind; k: inf.k
        }
        Texts {
            id: infTexts
            anchors { left: parent.left; leftMargin: inf.icon !== "" ? 70 : 20; right: infValue.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
            title: inf.title; hint: inf.hint; wrap: inf.wrap
        }
        Text {
            id: infValue
            anchors { right: parent.right; rightMargin: 20; verticalCenter: parent.verticalCenter }
            text: String(inf.value)
            color: m3.textDim
            font { family: m3.font; pixelSize: 15; weight: Font.Medium }
        }
    }
    component VolumeRow: SliderRow {
        property string what
        max: 1; step: 0.01; percent: true
        value: Sounds.level(what)
        onMoved: v => Sounds.set(what, v)
        onReleased: Sounds.toAndroid(what)
    }
    component Texts: Column {
        property bool wrap: false
        property bool big: false
        property string title
        property string hint
        spacing: 2
        Text {
            width: parent.width
            text: parent.title
            color: m3.text
            elide: Text.ElideRight
            font { family: m3.font; pixelSize: parent.big ? 21 : 16; weight: Font.Medium }
        }
        Text {
            width: parent.width
            visible: text !== ""
            text: parent.hint
            color: m3.textDim
            wrapMode: parent.wrap ? Text.Wrap : Text.NoWrap
            elide: parent.wrap ? Text.ElideNone : Text.ElideRight
            font { family: m3.font; pixelSize: 13 }
        }
    }

    component NavRow: Row_ {
        id: nav
        property string icon
        property string key: ""         // its page's icon
        property bool photo: false      // the user's picture instead
        property bool plain: false      // it does something, no page behind
        signal clicked()
        property string kind: "dark"
        implicitHeight: photo ? 88 : Theme.pad ? 64 : 74
        ruleAt: Theme.pad ? 68 : 76
        dim: enabled || !plain ? 1 : 0.55
        pressed: navTap.pressed
        Badge {
            id: badge
            anchors { left: parent.left; leftMargin: 14; verticalCenter: parent.verticalCenter }
            size: nav.photo ? 62 : Theme.pad ? 40 : 48
            k: nav.k
            pressed: navTap.pressed
            kind: nav.key !== "" ? hp.kindOf(nav.key) : nav.kind
            glyph: hp.glyphs[nav.key] ?? null
            icon: glyph || nav.photo ? "" : nav.key !== "" ? hp.pages[nav.key].icon : nav.icon
            nerd: nav.key !== "" && !glyph && !icon ? "\u{F359}" : ""        // Hyprland's
            Loader { active: nav.photo; anchors.fill: parent; sourceComponent: ProfilePhoto { radius: badge.radius; ink: badge.ink } }
        }
        Texts {
            anchors { left: badge.right; leftMargin: 14; right: arrow.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
            title: nav.title; hint: nav.hint; big: nav.photo
        }
        Icon {
            id: arrow
            visible: !nav.plain
            anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
            text: "chevron_right"; font.pixelSize: 24; color: m3.textDim
        }
        MouseArea { id: navTap; anchors.fill: parent; onClicked: nav.clicked() }
    }

    // Material's switch: the thumb grows and gets a check when it is on.
    component SwitchRow: Row_ {
        id: sw
        property string option
        property bool on: HyprSettings.values[option] === true
        property bool more: false       // a tap on its name opens something; only the switch switches
        property string icon            // with one: mint or white (kind) when it is on
        property Component glyph: null
        property string kind: "mint"
        readonly property bool marked: icon !== "" || glyph !== null
        signal toggled(bool v)
        signal opened()
        onToggled: v => { if (option !== "") HyprSettings.set(option, v) }
        implicitHeight: hint === "" && !marked ? (Theme.pad ? 54 : 60) : Theme.pad ? 64 : 74
        ruleAt: marked ? 68 : 20
        pressed: swTap.pressed
        Badge {
            id: swBadge
            visible: sw.marked
            anchors { left: parent.left; leftMargin: 14; verticalCenter: parent.verticalCenter }
            size: Theme.pad ? 40 : 48
            icon: sw.icon; glyph: sw.glyph
            kind: sw.on ? sw.kind : "dark"
            k: sw.k
            pressed: swTap.pressed
        }
        Texts {
            anchors { left: parent.left; leftMargin: sw.marked ? (Theme.pad ? 68 : 76) : 20; right: swTrack.left; rightMargin: sw.more ? 28 : 16; verticalCenter: parent.verticalCenter }
            title: sw.title; hint: sw.hint
        }
        Rectangle {
            id: swTrack
            anchors { right: parent.right; rightMargin: 20; verticalCenter: parent.verticalCenter }
            width: Theme.pad ? 56 : 52; height: Theme.pad ? 30 : 32; radius: Theme.pad ? 15 : hp.rad(16)
            color: sw.on ? m3.primary : m3.track
            border.width: Theme.pad ? 0 : Theme.neo ? 3 : sw.on ? 0 : Theme.hue(1, 2)
            border.color: m3.outline
            Behavior on color { Fade {} }
            Rectangle {
                property real size: Theme.pad ? 26 : swTap.pressed ? 28 : sw.on ? 24 : 16
                readonly property real long: Theme.pad ? (swTap.pressed ? 40 : 34) : size     // a capsule, longer while held
                property real centre: Theme.pad ? (sw.on ? 54 - long / 2 : 2 + long / 2) : sw.on ? 36 : 16
                Behavior on size { Spatial {} }
                Behavior on centre { Spatial {} }
                width: long; height: size; radius: hp.rad(size / 2)
                x: centre - width / 2
                anchors.verticalCenter: parent.verticalCenter
                color: Theme.pad ? "#ffffff" : sw.on ? m3.primaryInk : m3.outline
                Behavior on color { Fade {} }
                Icon {
                    anchors.centerIn: parent
                    visible: !Theme.pad
                    text: "check"; font.pixelSize: 17; color: m3.primary
                    opacity: sw.on ? 1 : 0
                    scale: sw.on ? 1 : 0.4
                    Behavior on opacity { NumberAnimation { duration: 150 } }
                    Behavior on scale { Spatial {} }
                }
            }
        }
        Rectangle {
            visible: sw.more
            anchors { right: swTrack.left; rightMargin: 16; verticalCenter: parent.verticalCenter }
            width: Theme.line(1); height: 32; color: Theme.edge(m3.track)
        }
        MouseArea { id: swTap; anchors.fill: parent
                    onClicked: m => { if (sw.more && m.x < swTrack.x - 16) sw.opened(); else sw.toggled(!sw.on) } }
    }

    // Joined buttons; the chosen one is a pill with a check.
    component ChoiceRow: Row_ {
        id: ch
        property string option
        property var choices: []
        property var current: HyprSettings.values[option]
        signal picked(var v)
        onPicked: v => { if (option !== "") HyprSettings.set(option, v) }
        implicitHeight: chText.implicitHeight + 44 + 12 + 32
        Texts {
            id: chText
            anchors { left: parent.left; leftMargin: 20; right: parent.right; rightMargin: 20; top: parent.top; topMargin: 16 }
            title: ch.title; hint: ch.hint
        }
        Row {
            anchors { left: parent.left; leftMargin: 20; right: parent.right; rightMargin: 20; bottom: parent.bottom; bottomMargin: 16 }
            spacing: m3.gap
            Repeater {
                model: ch.choices
                delegate: Rectangle {
                    id: seg
                    required property var modelData
                    required property int index
                    readonly property bool current: ch.current === modelData.v
                    width: (parent.width - m3.gap * (ch.choices.length - 1)) / ch.choices.length
                    height: 44
                    topLeftRadius: current || index === 0 ? hp.rad(22) : segTap.pressed ? hp.rad(12) : m3.inner
                    bottomLeftRadius: topLeftRadius
                    topRightRadius: current || index === ch.choices.length - 1 ? hp.rad(22) : segTap.pressed ? hp.rad(12) : m3.inner
                    bottomRightRadius: topRightRadius
                    Behavior on topLeftRadius { Spatial {} }
                    Behavior on topRightRadius { Spatial {} }
                    color: current ? Theme.qsWhite : m3.secondary
                    border { width: Theme.hue(1, Theme.line(0)); color: Theme.hue(Theme.hair, Theme.ink) }
                    Behavior on color { Fade {} }
                    Row {
                        anchors.centerIn: parent
                        spacing: 6
                        Icon { visible: seg.current; anchors.verticalCenter: parent.verticalCenter
                               text: "check"; font.pixelSize: 18; color: m3.primaryInk }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: seg.modelData.t
                            color: seg.current ? m3.primaryInk : m3.secondaryInk
                            font { family: m3.font; pixelSize: 15; weight: Font.Medium }
                        }
                    }
                    MouseArea {
                        id: segTap
                        anchors.fill: parent
                        onClicked: ch.picked(seg.modelData.v)
                    }
                }
            }
        }
    }

    // Presets, a colour of one's own (#: opens the keypad below) and no border
    // (transparent, so each window kind has its own choice).
    component SwatchRow: Row_ {
        id: swr
        property string option
        property var presets: []
        readonly property var colors: hp.borderOf(option)
        readonly property string key: colors.join(" ")
        readonly property bool custom: isCustom(key)
        function isCustom(key) {
            return key !== "" && key !== hp.noBorder[0] && !presets.some(p => p.join(" ") === key)
        }
        readonly property bool open: hp.editing === option
        property string draft           // hex digits typed
        property string own             // the last colour of one's own, aarrggbb
        onKeyChanged: if (isCustom(key)) own = key.split(" ")[0]
        readonly property string name: key === "" ? "" : key === hp.noBorder[0] ? "Sin borde"
            : key === (Theme.neo ? "ff000000" : presets[0].join(" ")) ? "Predeterminado" : "#" + colors[0].slice(2).toUpperCase()

        function toggle() {
            if (open) { hp.editing = ""; return }
            draft = own.slice(2).toUpperCase()
            if (own !== "") HyprSettings.setBorder(option, [own])
            hp.editing = option
        }
        function type(k) {
            if (k === "ok") { hp.editing = ""; return }
            if (k === "back") { draft = draft.slice(0, -1); return }
            draft = draft.length >= 6 ? k : draft + k       // a full one: start again
            if (draft.length === 6) HyprSettings.setBorder(option, ["ff" + draft.toLowerCase()])
        }

        readonly property real baseH: 16 + 22 + 12 + 48 + 16
        implicitHeight: baseH + (open ? editor.height + 16 : 0)
        Behavior on implicitHeight { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
        // keep the keypad in sight as it opens
        onHeightChanged: if (open) {
            const end = mapToItem(level2.contentItem, 0, height).y
            if (end > level2.contentY + level2.height) level2.contentY = end - level2.height
        }
        clip: true

        Texts {
            anchors { left: parent.left; leftMargin: 20; right: nameText.left; rightMargin: 8; top: parent.top; topMargin: 16 }
            title: swr.title
        }
        Text {
            id: nameText
            anchors { right: parent.right; rightMargin: 20; top: parent.top; topMargin: 18 }
            text: swr.name
            color: m3.textDim
            font { family: m3.font; pixelSize: 14; weight: Font.Medium }
        }
        Row {
            id: swatches
            x: 20; y: 50
            width: parent.width - 40
            spacing: (width - 48 * (swr.presets.length + 2)) / (swr.presets.length + 1)
            Repeater {
                model: swr.presets
                delegate: BorderSwatch {
                    required property var modelData
                    c0: "#" + modelData[0]
                    c1: "#" + modelData[modelData.length - 1]
                    current: swr.key === modelData.join(" ")
                    onClicked: { hp.editing = ""; HyprSettings.setBorder(swr.option, modelData) }
                }
            }
            BorderSwatch {
                c0: swr.own !== "" ? "#" + swr.own : m3.secondary
                c1: c0
                current: swr.custom
                glyph: "#"
                onClicked: swr.toggle()
            }
            BorderSwatch {
                c0: "transparent"; c1: c0
                current: swr.key === hp.noBorder[0]
                icon: "block"
                onClicked: { hp.editing = ""; HyprSettings.setBorder(swr.option, hp.noBorder) }
            }
        }

        // ── the hex keypad: the on-screen keyboard is under this window ──
        Column {
            id: editor
            x: 20; y: swr.baseH
            width: parent.width - 40
            spacing: 8
            visible: swr.height > swr.baseH + 1
            enabled: swr.open
            Rectangle {
                width: parent.width; height: 48; radius: hp.rad(24)
                color: m3.surface
                border { width: Theme.hue(1, Theme.line(0)); color: Theme.hue(Theme.hair, Theme.ink) }
                Text {
                    anchors { left: parent.left; leftMargin: 20; verticalCenter: parent.verticalCenter }
                    textFormat: Text.StyledText
                    text: "#" + swr.draft + '<font color="#5a5a5e">' + "RRGGBB".slice(swr.draft.length) + "</font>"
                    color: m3.text
                    font { family: m3.font; pixelSize: 20; weight: Font.Medium; letterSpacing: 2 }
                }
                Rectangle {
                    anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                    width: 28; height: 28; radius: hp.rad(14)
                    visible: swr.draft.length === 6
                    color: visible ? "#" + swr.draft : "transparent"
                    border { width: 1; color: m3.outline }
                }
            }
            Grid {
                columns: 6
                spacing: 6
                Repeater {
                    model: [..."0123456789ABCDEF", "back", "ok"]
                    delegate: Rectangle {
                        id: cap
                        required property string modelData
                        readonly property bool ok: modelData === "ok"
                        width: (editor.width - 30) / 6; height: 46
                        radius: hp.rad(capTap.pressed ? 10 : 16)
                        border { width: Theme.hue(1, Theme.line(0)); color: Theme.hue(Theme.hair, Theme.ink) }
                        color: ok ? Theme.qsWhite : capTap.pressed ? Theme.pick(m3.outline, Theme.mint) : m3.secondary
                        Text {
                            anchors.centerIn: parent
                            visible: cap.modelData.length === 1
                            text: cap.modelData
                            color: m3.text
                            font { family: m3.font; pixelSize: 19; weight: Font.Medium }
                        }
                        Icon {
                            anchors.centerIn: parent
                            visible: cap.modelData.length > 1
                            text: cap.ok ? "check" : "keyboard_backspace"
                            font.pixelSize: 22
                            color: cap.ok ? m3.primaryInk : m3.text
                        }
                        MouseArea { id: capTap; anchors.fill: parent; onClicked: swr.type(cap.modelData) }
                    }
                }
            }
        }
    }
    // Material's slider: thick track cut by a thin handle, a dot at its end.
    // In a page that scrolls: a drag moves it only once it goes sideways; a
    // tap jumps there.
    component SliderRow: Row_ {
        id: sl
        property string option
        property real min: 0
        property real max: 10
        property real step: 1
        property bool percent: false
        property string unit: ""
        property string icon            // with one, at its left
        property string kind: "mint"
        readonly property real inset: icon !== "" ? (Theme.pad ? 68 : 78) : 20
        ruleAt: inset
        property real value: HyprSettings.num(option, min)
        signal moved(real v)
        signal released()
        onMoved: v => { if (option !== "") HyprSettings.set(option, v) }
        readonly property real frac: Math.max(0, Math.min(1, (value - min) / (max - min)))
        implicitHeight: 96

        Badge {
            visible: sl.icon !== ""
            anchors { left: parent.left; leftMargin: 14; verticalCenter: parent.verticalCenter }
            size: Theme.pad ? 40 : 48
            icon: sl.icon
            kind: Math.round(sl.frac * 100) > 0 ? sl.kind : "dark"
            k: sl.k
            pressed: drag.sliding
        }
        Texts {
            anchors { left: parent.left; leftMargin: sl.inset; right: num.left; rightMargin: 8; top: parent.top; topMargin: 14 }
            title: sl.title
        }
        Text {
            id: num
            anchors { right: parent.right; rightMargin: 20; top: parent.top; topMargin: 16 }
            text: sl.percent ? Math.round(sl.value * 100) + " %"
                : (sl.step < 1 ? sl.value.toFixed(1) : String(Math.round(sl.value))) + (sl.unit ? " " + sl.unit : "")
            color: drag.sliding ? m3.primaryText : m3.textDim
            font { family: m3.font; pixelSize: 14; weight: Font.Medium }
        }
        Item {
            id: track
            anchors { left: parent.left; right: parent.right; leftMargin: sl.inset; rightMargin: 20
                      bottom: parent.bottom; bottomMargin: 10 }
            height: 42
            readonly property real hx: sl.frac * Math.min(1, Math.max(0, sl.k)) * (width - 4)       // left of the handle's place
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: Math.max(0, track.hx - (Theme.pad ? 0 : 6)); height: Theme.pad ? 6 : Theme.hue(4, 28)
                visible: width > 2
                topLeftRadius: Math.min(hp.rad(14), width / 2); bottomLeftRadius: topLeftRadius; topRightRadius: hp.rad(4); bottomRightRadius: topRightRadius
                color: m3.slide
                border { width: Theme.pad ? 0 : Theme.hue(1, Theme.line(0)); color: Theme.hue(Theme.hair, Theme.ink) }
            }
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                x: track.hx + (Theme.pad ? 0 : 10)
                width: Math.max(0, track.width - x); height: Theme.pad ? 6 : Theme.hue(4, 28)
                visible: width > 2
                topLeftRadius: hp.rad(4); bottomLeftRadius: topLeftRadius; topRightRadius: Math.min(hp.rad(14), width / 2); bottomRightRadius: topRightRadius
                color: Theme.hue("#3dffffff", m3.secondary)
                border { width: Theme.pad ? 0 : Theme.hue(1, Theme.line(0)); color: Theme.hue(Theme.hair, Theme.ink) }
                Rectangle {
                    visible: parent.width > 18 && !Theme.mango
                    anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                    width: 4; height: 4; radius: hp.rad(2)
                    color: Theme.edge(m3.primary)
                }
            }
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                x: Theme.pad ? track.hx * (track.width - width) / Math.max(1, track.width - 4) : track.hx + 2 - width / 2
                width: Theme.pad ? (drag.sliding ? 44 : 38) : Theme.neo ? 6 : drag.sliding ? 2 : 4; height: Theme.pad ? (drag.sliding ? 28 : 24) : Theme.hue(26, 42); radius: hp.rad(width / 2)
                Behavior on width { Spatial {} }
                color: Theme.pad ? "#ffffff" : Theme.edge(m3.primary)
            }
        }
        MouseArea {
            id: drag
            anchors.fill: parent
            property real x0: 0
            property real y0: 0
            property bool sliding: false
            property bool tap: false        // has not left its place
            preventStealing: sliding
            function put(mx) {
                const f = Math.max(0, Math.min(1, (mx - track.x - 2) / (track.width - 4)))
                const n = Math.round((sl.min + f * (sl.max - sl.min)) / sl.step) * sl.step
                sl.moved(Math.round(n * 100) / 100)
            }
            onPressed: mouse => { x0 = mouse.x; y0 = mouse.y; sliding = false; tap = true }
            onPositionChanged: mouse => {
                const dx = Math.abs(mouse.x - x0), dy = Math.abs(mouse.y - y0)
                if (tap && Math.max(dx, dy) > 8) { tap = false; sliding = dx > dy }
                if (sliding) put(mouse.x)
            }
            onReleased: mouse => { if (tap) put(mouse.x); if (tap || sliding) sl.released(); tap = sliding = false }
            onCanceled: tap = sliding = false
        }
    }

    component PillButton: Rectangle {
        id: pb
        property string icon
        property string label
        property bool filled: false
        property bool white: false
        signal clicked()
        readonly property color ink: white ? Theme.hue("#ffffff", m3.primaryInk) : filled ? m3.primaryInk : m3.secondaryInk
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.preferredWidth: 1
        radius: hp.rad(pbTap.pressed ? 14 : height / 2)        // Material: squarer while pressed
        Behavior on radius { Spatial {} }
        color: white ? (pbTap.pressed ? Theme.qsPlainPress : Theme.qsPlain) : filled ? m3.primary : m3.secondary
        Behavior on color { Fade {} }
        opacity: enabled ? 1 : 0.38
        border { width: Theme.hue(1, Theme.line(0)); color: Theme.hue(Theme.hair, Theme.ink) }
        Row {
            anchors.centerIn: parent
            spacing: 8
            Icon { anchors.verticalCenter: parent.verticalCenter; text: pb.icon; font.pixelSize: pb.label === "" ? 28 : 21; color: pb.ink }
            Text {
                visible: text !== ""
                anchors.verticalCenter: parent.verticalCenter
                text: pb.label
                color: pb.ink
                font { family: m3.font; pixelSize: 16; weight: Font.Medium }
            }
        }
        MouseArea { id: pbTap; anchors.fill: parent; onClicked: pb.clicked() }
    }

    // ── preview: two windows, real size ─────────────────────────────────
    component Preview: Rectangle {
        id: preview
        Layout.fillWidth: true
        implicitHeight: hp.height > 800 ? 150 : 96
        radius: m3.outer
        clip: true
        color: Theme.pick("#48484a", Theme.panelBack)
        readonly property real out: HyprSettings.num("general.gaps_out", 6)
        readonly property real gap: 2 * HyprSettings.num("general.gaps_in", Theme.pick(7, 10))
        readonly property real winW: (width - 2 * out - gap) / 2
        PreviewWindow {
            x: preview.out; y: preview.out
            width: preview.winW; height: preview.height - 2 * preview.out
            focused: true
        }
        PreviewWindow {
            x: preview.out + preview.winW + preview.gap; y: preview.out
            width: preview.winW; height: preview.height - 2 * preview.out
        }
    }
    component PreviewWindow: Rectangle {
        id: win
        property bool focused: false
        readonly property real line: HyprSettings.num("general.border_size", 2)
        readonly property var cols: hp.borderOf(focused ? "general.col.active_border" : "general.col.inactive_border")
        readonly property color c0: cols.length ? "#" + cols[0] : "#aa595959"
        readonly property color c1: cols.length ? "#" + cols[cols.length - 1] : "#aa595959"
        radius: Math.min(HyprSettings.num("decoration.rounding", 30), height / 2)
        opacity: HyprSettings.num(focused ? "decoration.active_opacity" : "decoration.inactive_opacity", 1)
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: win.c0 }
            GradientStop { position: 1; color: win.c1 }
        }
        Rectangle {
            anchors { fill: parent; margins: win.line }
            radius: Math.max(0, win.radius - win.line)
            color: Theme.pick("#121214", "#ffffff")
            Text {
                anchors.centerIn: parent
                text: win.focused ? "Activa" : "Inactiva"
                color: win.focused ? m3.text : m3.textDim
                font { family: m3.font; pixelSize: 13; weight: Font.Medium }
            }
        }
    }
}
