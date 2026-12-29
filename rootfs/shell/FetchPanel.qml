// What fastfetch says of the phone (with the user's own config, its logo and
// colours left out), grown out of the bar of the quick settings' last row
// (GrowPanel.qml): a header, a ring each for memory, disk and battery, and a
// tile for each of the rest. Asked again each time the quick settings open
// (~0.1 s).
import Quickshell
import Quickshell.Io
import QtQuick

GrowPanel {
    id: fp
    spacing: 12

    property string title: ""       // user@host
    property var rows: []           // [{ k, v }]
    readonly property string os: {
        const r = rows.find(r => r.k === "OS")
        return r ? r.v.replace(/ (aarch64|x86_64)$/, "") : ""
    }
    function refresh() { proc.running = true }

    // ── the rings: "4.36 GiB / 14.63 GiB (30%)" ─────────────────────────
    function row(re) { return rows.find(r => re.test(r.k)) }
    function frac(re) { const r = row(re), m = r && r.v.match(/(\d+)%/); return m ? m[1] / 100 : 0 }
    function used(re) {
        const r = row(re), m = r && r.v.match(/([\d.]+) (\w)iB \/ ([\d.]+) (\w)iB/)
        if (!m) return ""
        const n = s => (+s >= 10 ? Math.round(+s) : (+s).toFixed(1)).toString().replace(".", ",")
        return n(m[1]) + (m[2] === m[4] ? "" : " " + m[2] + "B") + " de " + n(m[3]) + " " + m[4] + "B"
    }
    // ── the tiles ───────────────────────────────────────────────────────
    readonly property var looks: ({
        Host:     { t: "Teléfono",    icon: "smartphone" },
        Kernel:   { t: "Núcleo",      icon: "memory" },
        Uptime:   { t: "Encendido",   icon: "schedule" },
        Packages: { t: "Paquetes",    icon: "deployed_code" },
        Shell:    { t: "Intérprete",  icon: "terminal" },
        Display:  { t: "Pantalla",    icon: "smartphone" },
        WM:       { t: "Escritorio",  icon: "select_window" },
        CPU:      { t: "Procesador",  icon: "developer_board" },
        GPU:      { t: "Gráfica",     icon: "view_in_ar" },
        Swap:     { t: "Intercambio", icon: "swap_horiz" },
        Locale:   { t: "Idioma",      icon: "translate" },
    })
    function short(v) { return v.replace(/\(TM\) ?|Qualcomm |\[Integrated\]|\(Wayland\)/g, "").replace(/ +/g, " ").trim() }
    readonly property var tiles: rows.filter(r => !/^(OS|Memory|Disk|Battery)/.test(r.k))

    Item {
        id: head
        property real k: 1
        width: parent.width; height: 60
        opacity: Math.min(1, k)
        Rise { id: headRise; item: head }
        Connections { target: fp; function onEntering() { headRise.restart() } }
        Badge { id: logo; anchors.verticalCenter: parent.verticalCenter; size: 56; kind: "mint"; nerd: "\u{F303}"; k: head.k }      // Arch
        Column {
            anchors { left: logo.right; leftMargin: 14; right: parent.right; verticalCenter: parent.verticalCenter }
            spacing: 2
            Label { width: parent.width; elide: Text.ElideRight; text: fp.os || "Sistema"; font.pixelSize: 21; color: Theme.qsRowInk }
            Label { width: parent.width; elide: Text.ElideRight; text: fp.title; font { pixelSize: 14; weight: Font.Normal } color: Theme.qsRowInkDim }
        }
        Process {
            id: proc
            // from the user's shell: fastfetch names the one it was started from
            command: [Quickshell.env("SHELL") || "sh", "-c", "fastfetch --logo none --pipe; true"]
            stdout: StdioCollector {
                onStreamFinished: {
                    const out = []
                    for (const l of text.replace(/\x1b\[[0-9;]*m/g, "").split("\n")) {
                        const m = l.match(/^\s*([^:]+): +(.+?)\s*$/)
                        if (!m) { if (/^\S+@\S+$/.test(l.trim())) fp.title = l.trim(); continue }
                        // the terminal would be this shell; the battery's own name says nothing
                        if (m[1] === "Terminal") continue
                        out.push({ k: m[1].replace(/^Battery.*/, "Battery").replace("Window Manager", "WM"), v: m[2] })
                    }
                    if (out.length) fp.rows = out
                }
            }
        }
    }
    Rectangle {
        visible: fp.height > 700        // on its side there is no height for them
        width: parent.width; height: 148
        radius: Theme.r(24)
        color: Theme.qsTile
        border { width: Theme.hue(1, Theme.line(0)); color: Theme.hue(Theme.hair, Theme.ink) }
        Row {
            anchors { fill: parent; topMargin: 14 }
            Repeater {
                model: [{ t: "Memoria", icon: "memory_alt", re: /^Memory/ }, { t: "Disco", icon: "hard_drive", re: /^Disk/ },
                        { t: "Batería", icon: "bolt", re: null }]
                Gauge {
                    id: gauge
                    required property var modelData
                    required property int index
                    width: parent.width / 3
                    title: modelData.t; icon: modelData.icon
                    frac: modelData.re ? fp.frac(modelData.re) : Status.batteryPct / 100
                    hint: modelData.re ? fp.used(modelData.re) : Status.charging ? "Cargando" : "Sin cargar"
                    tint: index === 1 ? Theme.qsWhite : index === 2 ? Theme.hue(Theme.orange, Theme.qsMint) : Theme.qsMint
                    Rise { id: gaugeRise; item: gauge; order: 1 + gauge.index * 2 }
                    Connections { target: fp; function onEntering() { gaugeRise.restart() } }
                }
            }
        }
    }
    Grid {
        id: grid
        width: parent.width
        columns: 2
        spacing: Theme.pick(4, -3)
        Repeater {
            model: fp.tiles
            delegate: Rectangle {
                id: tile
                required property var modelData
                required property int index
                property real k: 1
                readonly property var look: fp.looks[modelData.k] ?? { t: modelData.k, icon: "info" }
                readonly property int n: fp.tiles.length
                readonly property int lastRow: Math.floor((n - 1) / 2)
                readonly property bool wide: index === n - 1 && n % 2 === 1       // alone in its row
                readonly property int big: Theme.r(24)
                readonly property int small: Theme.r(8)
                width: wide ? grid.width : (grid.width - grid.spacing) / 2
                height: 62
                topLeftRadius: index === 0 ? big : small
                topRightRadius: index === 1 || n === 1 ? big : small
                bottomLeftRadius: Math.floor(index / 2) === lastRow && index % 2 === 0 ? big : small
                bottomRightRadius: index === n - 1 ? big : small
                color: Theme.qsTile
                border { width: Theme.hue(1, Theme.line(0)); color: Theme.hue(Theme.hair, Theme.ink) }
                opacity: Math.min(1, k)
                Rise { id: tileRise; item: tile; order: 3 + Math.floor(tile.index / 2) }
                Connections { target: fp; function onEntering() { tileRise.restart() } }
                Badge { id: mark; x: 12; anchors.verticalCenter: parent.verticalCenter; size: 38; icon: tile.look.icon; k: tile.k }
                Column {
                    anchors { left: mark.right; leftMargin: 10; right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                    Label { text: tile.look.t; font { pixelSize: 12; weight: Font.Normal } color: Theme.qsRowInkDim }
                    Label {
                        width: parent.width
                        text: fp.short(tile.modelData.v)
                        font.pixelSize: 13; lineHeight: 0.95
                        color: Theme.qsRowInk
                        wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight
                    }
                }
            }
        }
    }
}
