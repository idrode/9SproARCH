// Making or changing a widget: prices (one coin or a list, which coins) or
// the music (MusicWidget.qml), and how it will look. Opened from an empty place of the home screen (long
// press), hyperV's menu, or a widget's own ("Editar").
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQuick

PanelWindow {
    id: sheet
    required property var home
    property bool open: false
    property int index: -1               // the home item being changed; -1: a new one
    property var cell: null              // where the finger was
    property string type: "coin"
    property var picked: []
    property var rows: []                // [symbol, base, quote, kind], every one there is
    property var mine: []                // the app's own list, shown before searching
    property bool typedHere: false
    property string note: ""
    readonly property int max: 8

    readonly property bool music: type === "music"
    function show(i, where, kind) {
        const it = i >= 0 ? home.items[i] : null
        index = it && it.widget ? i : -1
        cell = where
        type = index >= 0 ? it.widget.type : kind || "coin"
        picked = index >= 0 ? it.widget.symbols.slice() : music ? [] : ["BINANCE:BTCUSDT"]
        query.text = ""; note = ""
        open = true
        if (!rows.length) symbols.running = true
    }
    function close() {
        open = false
        query.focus = false
        if (typedHere && Status.keyboardShown) Status.setKeyboard(false)
        typedHere = false
    }
    function setType(t) {
        type = t; note = ""
        if (t === "music") picked = []
        else if (!picked.length) picked = ["BINANCE:BTCUSDT"]
        else if (t === "coin") picked = picked.slice(0, 1)
    }
    function toggle(s) {
        note = ""
        if (type === "coin") { picked = [s]; return }
        if (picked.includes(s)) picked = picked.filter(x => x !== s)
        else if (picked.length >= max) note = "Como mucho " + max + " monedas"
        else picked = picked.concat([s])
    }
    function done() {
        if (!picked.length && !music) return
        if (home.putWidget(index, { type: type, symbols: picked }, cell)) close()
        else note = "No hay sitio en el escritorio: quita o mueve algo"
    }
    // same coin first, then those beginning so, then the rest; dollars before
    readonly property var found: {
        const q = query.text.toUpperCase().replace(/[^A-Z0-9]/g, "")
        if (q === "") return mine
        const out = []
        for (const r of rows) {
            const b = r[1].toUpperCase(), t = r[0].slice(r[0].indexOf(":") + 1).replace(/\.P$/, "").toUpperCase()
            const k = b === q ? 0 : t === q ? 1 : t.startsWith(q) ? 2 : t.includes(q) ? 3 : -1
            if (k >= 0) out.push([(r[2].startsWith("USD") || k === 1 ? 0 : 1000) + k * 100 + t.length, r])
        }
        return out.sort((a, b) => a[0] - b[0]).slice(0, 50).map(x => x[1])
    }
    Process {
        id: symbols
        command: [Crypto.app, "--symbols"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { const d = JSON.parse(text); sheet.mine = d.list; sheet.rows = d.all }
                catch (e) { sheet.note = "No se pudo cargar la lista de monedas" }
            }
        }
    }
    Binding { target: Crypto; property: "preview"; value: sheet.open ? sheet.picked : [] }

    visible: open
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "nx769j-widgets"
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
    TouchLog { name: "nx769j-widgets" }

    readonly property bool wide: width > height
    readonly property real below: Status.keyboardShown ? (wide ? 260 : 370) + Theme.navHeight : Theme.navHeight + 10

    Rectangle {
        anchors.fill: parent
        color: Theme.pick("#000000", Theme.white); opacity: 0.6
        MouseArea { anchors.fill: parent; onClicked: sheet.close() }
    }
    Rectangle {
        id: card
        width: Math.min(parent.width - 20, 540)
        anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: Theme.barHeight + 8; bottom: parent.bottom; bottomMargin: sheet.below }
        radius: Theme.r(32)
        color: Theme.pick("#121214", Theme.white)
        border.width: Theme.line(1); border.color: Theme.edge("#22ffffff")
        clip: true
        MouseArea { anchors.fill: parent }

        // title, and the button that ends it
        Label { id: title; x: 20; y: 16; height: 40; text: sheet.index >= 0 ? "Editar widget" : "Nuevo widget"; font.pixelSize: 20; font.weight: Font.DemiBold }
        Rectangle {
            id: ok
            anchors { right: parent.right; rightMargin: 16; top: parent.top; topMargin: 16 }
            width: 108; height: 40; radius: Theme.r(20)
            color: Theme.qsMint; opacity: sheet.picked.length || sheet.music ? 1 : 0.35
            border.width: Theme.line(0); border.color: Theme.ink
            Label { anchors.centerIn: parent; text: sheet.index >= 0 ? "Guardar" : "Añadir"; font.pixelSize: 15; font.weight: Font.DemiBold; color: Theme.qsMintInk }
            MouseArea { anchors.fill: parent; onClicked: sheet.done() }
        }
        // one coin / list
        Row {
            id: kinds
            x: 16; y: 68; spacing: 8
            Repeater {
                model: [["coin", "Una moneda", "monitoring"], ["list", "Lista", "format_list_bulleted"], ["music", "Música", "music_note"]]
                Rectangle {
                    id: kind
                    required property var modelData
                    readonly property bool on: sheet.type === modelData[0]
                    width: (card.width - 48) / 3; height: 44; radius: Theme.r(22)
                    color: on ? Theme.qsWhite : Theme.qsRow
                    border.width: Theme.line(0); border.color: Theme.ink
                    Row {
                        anchors.centerIn: parent; spacing: 8
                        Icon { height: parent.height; text: kind.modelData[2]; font.pixelSize: 20; color: kind.on ? Theme.qsWhiteInk : Theme.qsRowInk }
                        Label { text: kind.modelData[1]; font.pixelSize: 15; color: kind.on ? Theme.qsWhiteInk : Theme.qsRowInk }
                    }
                    MouseArea { anchors.fill: parent; onClicked: sheet.setType(kind.modelData[0]) }
                }
            }
        }
        // as it will be (no room for it with the keyboard on its side)
        Item {
            id: look
            readonly property var s: sheet.home.spanOf({ type: sheet.type, symbols: sheet.picked })
            readonly property bool shown: card.height > 560
            anchors { top: kinds.bottom; topMargin: 14; horizontalCenter: parent.horizontalCenter }
            width: Math.min(card.width - 32, s.w * sheet.home.cellW - 16); height: shown ? s.h * sheet.home.cellH - 14 : 0
            visible: shown
            MusicWidget { anchors.fill: parent; visible: sheet.music; border.width: Theme.line(1); border.color: Theme.edge("#33ffffff") }
            CryptoWidget { visible: !sheet.music; anchors.fill: parent; spec: ({ type: sheet.type, symbols: sheet.picked }); border.width: Theme.line(1); border.color: Theme.edge("#33ffffff") }
        }
        Rectangle {
            id: search
            visible: !sheet.music
            anchors { top: look.bottom; topMargin: look.shown ? 14 : 0; left: parent.left; right: parent.right; leftMargin: 16; rightMargin: 16 }
            height: 48; radius: Theme.r(24)
            color: Theme.qsField
            border.width: Theme.line(1); border.color: Theme.edge(query.activeFocus ? Theme.qsMint : Theme.qsHairline)
            Icon { x: 16; height: parent.height; text: "search"; font.pixelSize: 21; color: Theme.qsInkVariant }
            TextInput {
                id: query
                anchors { fill: parent; leftMargin: 48; rightMargin: 16 }
                verticalAlignment: TextInput.AlignVCenter
                color: Theme.fg; font { family: Theme.font; pixelSize: 16 }
                clip: true
                Label { anchors.fill: parent; visible: query.text === ""; text: "Buscar moneda"; font.pixelSize: 16; color: Theme.qsFaint }
            }
            MouseArea {
                anchors.fill: parent
                onClicked: {
                    query.forceActiveFocus()
                    if (!Status.keyboardShown) { Status.setKeyboard(true); sheet.typedHere = true }
                }
            }
        }
        Label {
            id: noteLine
            anchors { top: search.bottom; topMargin: 6; left: parent.left; leftMargin: 24 }
            height: 22
            text: sheet.note !== "" ? sheet.note : sheet.music ? "La canción de Lemon, con sus botones" : sheet.type === "list" ? sheet.picked.length + " de " + sheet.max + " monedas" : symbols.running ? "Cargando monedas…" : "Toca la moneda que quieras"
            color: sheet.note !== "" ? Theme.qsError : Theme.qsInkVariant; font.pixelSize: 13
        }
        ListView {
            anchors { top: noteLine.bottom; topMargin: 4; left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 16; rightMargin: 16 }
            clip: true
            spacing: 4
            model: sheet.music ? [] : sheet.found
            footer: Item { height: 14 }
            delegate: Rectangle {
                id: coinRow
                required property var modelData
                readonly property bool on: sheet.picked.includes(modelData[0])
                width: ListView.view.width; height: 54; radius: Theme.r(18)
                color: rowTap.pressed ? Theme.qsRowPress : on ? Theme.pick("#26262a", Theme.cyan) : "transparent"
                CoinBadge { id: badge; x: 10; anchors.verticalCenter: parent.verticalCenter; size: 32; base: coinRow.modelData[1] }
                Column {
                    anchors { left: badge.right; leftMargin: 12; verticalCenter: parent.verticalCenter }
                    Label { text: coinRow.modelData[1] + (coinRow.modelData[2] ? " / " + coinRow.modelData[2] : ""); font.pixelSize: 15; font.weight: Font.DemiBold }
                    Label { text: coinRow.modelData[3]; font.pixelSize: 11; color: Theme.qsInkVariant }
                }
                Icon {
                    anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                    text: "check_circle"; font.pixelSize: 24; renderType: Text.NativeRendering
                    visible: coinRow.on; color: Theme.qsMintText
                }
                MouseArea { id: rowTap; anchors.fill: parent; onClicked: sheet.toggle(coinRow.modelData[0]) }
            }
        }
    }
}
