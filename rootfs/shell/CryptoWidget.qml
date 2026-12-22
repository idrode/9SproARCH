// A widget of the home screen with prices from hyperV (Crypto.qml).
// spec: { type: "coin", symbols: [one] }: price, change in 24 h and its line;
//       { type: "list", symbols: [...] }: a row for each, two columns past four.
import QtQuick

Rectangle {
    id: w
    property var spec: ({ type: "coin", symbols: [] })
    readonly property bool list: spec.type === "list"
    readonly property var symbols: spec.symbols || []
    // the coin under a point of the widget, to open it
    function symbolAt(px, py) {
        if (!list) return symbols[0] || ""
        const c = px > width / 2 && grid.columns === 2 ? 1 : 0
        const r = Math.max(0, Math.min(grid.rows - 1, Math.floor((py - grid.y) / (grid.height / grid.rows))))
        return symbols[r * grid.columns + c] || ""
    }

    radius: Theme.r(26)
    color: Theme.pick("#000000", Theme.white)
    border.width: Theme.line(0); border.color: Theme.ink
    HardShadow { off: 5 }

    component Coin: Rectangle {
        property string base: ""
        width: 26; height: width; radius: width / 2
        color: Crypto.coinColor(base)
        Label { anchors.centerIn: parent; text: parent.base.charAt(0).toUpperCase(); font.pixelSize: parent.width * 0.5; font.weight: Font.Bold; color: "#ffffff" }
    }

    // ── One coin ────────────────────────────────────────────────────────
    Item {
        id: one
        visible: !w.list
        anchors { fill: parent; margins: 14 }
        opacity: Crypto.stale ? 0.45 : 1
        readonly property var d: Crypto.about(w.symbols[0] || "")
        Sparkline {
            anchors { right: parent.right; bottom: parent.bottom; left: price.right; leftMargin: 12 }
            height: parent.height - 34
            values: one.d.spark; color: Crypto.upColor(one.d.up)
        }
        Coin { id: coin; base: one.d.base }
        Label {
            anchors { left: coin.right; leftMargin: 8; verticalCenter: coin.verticalCenter }
            text: one.d.base; font.pixelSize: 17; font.weight: Font.Bold
            width: Math.min(implicitWidth, pct.x - x - 6); elide: Text.ElideRight
        }
        Label {
            id: pct
            anchors { right: parent.right; verticalCenter: coin.verticalCenter }
            text: one.d.pct; font.pixelSize: 15; font.weight: Font.DemiBold; color: Crypto.upColor(one.d.up)
        }
        Column {
            id: price
            anchors { left: parent.left; bottom: parent.bottom }
            Label { text: one.d.last; font.family: Theme.barFont; font.pixelSize: text.length > 9 ? 17 : 21; font.weight: Font.Bold }
            Label { text: one.d.kind; font.pixelSize: 10; color: Theme.fgDim }
        }
    }

    // ── Several ─────────────────────────────────────────────────────────
    Grid {
        id: grid
        visible: w.list
        x: 14; y: 8
        width: parent.width - 28; height: parent.height - 16
        columns: w.symbols.length > 4 ? 2 : 1
        rows: w.symbols.length > 4 ? Math.ceil(w.symbols.length / 2) : Math.max(1, w.symbols.length)
        columnSpacing: 26
        opacity: Crypto.stale ? 0.45 : 1
        Repeater {
            model: w.list ? w.symbols : []
            Item {
                id: row
                required property string modelData
                readonly property var d: Crypto.about(modelData)
                width: (grid.width - (grid.columns - 1) * grid.columnSpacing) / grid.columns
                height: grid.height / grid.rows
                Coin { id: dot; anchors.verticalCenter: parent.verticalCenter; base: row.d.base }
                Column {
                    anchors { left: dot.right; leftMargin: 9; right: nums.left; rightMargin: 6; verticalCenter: parent.verticalCenter }
                    Label { width: parent.width; text: row.d.base; font.pixelSize: 15; font.weight: Font.Bold; elide: Text.ElideRight }
                    Label { width: parent.width; text: row.d.kind.replace("Hyperliquid", "HL").replace("Perpetuo", "Perp"); font.pixelSize: 9; color: Theme.fgDim; elide: Text.ElideRight }
                }
                Column {
                    id: nums
                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                    Label { anchors.right: parent.right; text: row.d.last; font.family: Theme.barFont; font.pixelSize: text.length > 9 ? 12 : 14; font.weight: Font.DemiBold }
                    Label { anchors.right: parent.right; text: row.d.pct; font.pixelSize: 12; color: Crypto.upColor(row.d.up) }
                }
            }
        }
    }
}
