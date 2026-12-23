// Recent calls: those in a row with the same person are one row.
import QtQuick
import QtQuick.Controls.Basic
import Telefono

Item {
    id: page
    property bool onlyMissed: false
    property int openRow: -1
    readonly property var rows: {
        const out = []
        for (const c of win.calls) {
            const missed = c.incoming && !c.answered && !c.rejected
            if (onlyMissed && !missed) continue
            const k = Tel.key(c.number), day = Fmt.day(c.start), last = out[out.length - 1]
            if (last && last.key === k && last.missed === missed && last.day === day) { last.ids.push(c.id); continue }
            out.push({ key: k, day: day, missed: missed, call: c, ids: [c.id] })
        }
        return out
    }
    onRowsChanged: openRow = -1

    ListView {
        id: list
        anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
        model: page.rows
        clip: true
        bottomMargin: 20
        header: Column {
            width: list.width
            Item { width: 1; height: 22 }
            Item {
                width: parent.width; height: 44
                T { x: 12; text: "Recientes"; font.pixelSize: 34; font.weight: Font.Bold }
                Sym {
                    anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                    visible: win.calls.length > 0
                    text: "delete_sweep"; color: Theme.fgDim
                    MouseArea { anchors.fill: parent; anchors.margins: -12; onClicked: ask.open = true }
                }
            }
            Item { width: 1; height: 14 }
            Row {
                x: 8; spacing: 8
                Repeater {
                    model: ["Todas", "Perdidas"]
                    Rectangle {
                        required property string modelData
                        required property int index
                        readonly property bool on: page.onlyMissed === (index === 1)
                        width: name.implicitWidth + 34; height: 38; radius: 19
                        color: on ? Theme.fg : Theme.card
                        T { id: name; anchors.centerIn: parent; text: parent.modelData; font.pixelSize: 14; color: parent.on ? "#000000" : Theme.fg }
                        MouseArea { anchors.fill: parent; onClicked: page.onlyMissed = parent.index === 1 }
                    }
                }
            }
            Item { width: 1; height: 14 }
            T {
                visible: page.rows.length === 0
                width: parent.width; topPadding: 120; horizontalAlignment: Text.AlignHCenter
                text: page.onlyMissed ? "No hay llamadas perdidas" : "Todavía no hay llamadas"
                color: Theme.fgDim
            }
        }
        delegate: Rectangle {
            id: row
            required property var modelData
            required property int index
            readonly property var c: modelData.call
            readonly property bool open: page.openRow === index
            width: list.width; height: open ? 140 : 72
            radius: Theme.radius
            clip: true
            color: open ? Theme.card : tap.pressed ? Theme.cardPress : "transparent"
            Behavior on height { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
            MouseArea { id: tap; width: parent.width; height: 72; onClicked: page.openRow = row.open ? -1 : row.index }
            Avatar { id: av; x: 10; y: 13; size: 46; name: Fmt.who(row.c); photo: row.c.photo || "" }
            Column {
                anchors { left: av.right; leftMargin: 14; right: callBtn.left; rightMargin: 8 }
                y: 14; spacing: 4
                T {
                    width: parent.width; elide: Text.ElideRight; font.pixelSize: 17
                    text: Fmt.who(row.c) + (row.modelData.ids.length > 1 ? "  (" + row.modelData.ids.length + ")" : "")
                    color: row.modelData.missed ? Theme.danger : Theme.fg
                }
                Row {
                    spacing: 5
                    Sym {
                        text: row.modelData.missed ? "call_missed" : row.c.incoming ? "call_received" : "call_made"
                        font.pixelSize: 16; color: row.modelData.missed ? Theme.danger : Theme.accent
                    }
                    T {
                        font.pixelSize: 13; color: Theme.fgDim
                        text: (row.modelData.day === "Hoy" ? "" : row.modelData.day + ", ") + Fmt.hour(row.c.start)
                              + (row.c.answered && row.c.end > row.c.answered ? "  ·  " + Fmt.length(row.c.end - row.c.answered)
                                 : row.c.rejected && row.c.incoming ? "  ·  Rechazada" : "")
                    }
                }
            }
            Rectangle {
                id: callBtn
                anchors { right: parent.right; rightMargin: 8 }
                y: 12; width: 48; height: 48; radius: 24
                visible: row.c.number !== ""
                color: cTap.pressed ? Theme.cardPress : "transparent"
                Sym { anchors.centerIn: parent; text: "call"; color: Theme.accent; filled: true }
                MouseArea { id: cTap; anchors.fill: parent; onClicked: win.dial(row.c.number) }
            }
            Row {
                y: 80; x: 10; spacing: 8
                visible: row.height > 90
                Repeater {
                    model: [{ i: "chat_bubble", t: "Mensaje", k: "sms" }, { i: "content_copy", t: "Copiar", k: "copy" }, { i: "delete", t: "Borrar", k: "del" }]
                    Rectangle {
                        required property var modelData
                        width: (row.width - 36) / 3; height: 48; radius: 24
                        color: aTap.pressed ? "#3a3a3f" : Theme.cardPress
                        Row {
                            anchors.centerIn: parent; spacing: 8
                            Sym { text: parent.parent.modelData.i; font.pixelSize: 19 }
                            T { text: parent.parent.modelData.t; font.pixelSize: 14 }
                        }
                        MouseArea {
                            id: aTap; anchors.fill: parent
                            onClicked: {
                                const k = parent.modelData.k
                                if (k === "sms") Tel.launch("messages", row.c.number)
                                else if (k === "copy") { Tel.copy(row.c.number); toast.show("Número copiado") }
                                else for (const id of row.modelData.ids) Tel.order("delete-call", String(id), "")
                            }
                        }
                    }
                }
            }
        }
    }

    // delete them all?
    Rectangle {
        id: ask
        property bool open: false
        anchors.fill: parent
        visible: open; color: "#c0000000"
        MouseArea { anchors.fill: parent; onClicked: ask.open = false }
        Rectangle {
            anchors.centerIn: parent
            width: Math.min(parent.width - 60, 420); height: 170; radius: 28; color: Theme.card
            T { x: 24; y: 28; width: parent.width - 48; wrapMode: Text.Wrap; text: "¿Borrar todo el registro de llamadas?"; font.pixelSize: 18 }
            Row {
                anchors { right: parent.right; bottom: parent.bottom; margins: 16 }
                spacing: 8
                Repeater {
                    model: ["Cancelar", "Borrar"]
                    Rectangle {
                        required property string modelData
                        required property int index
                        width: 118; height: 48; radius: 24
                        color: index ? Theme.fg : Theme.cardPress
                        T { anchors.centerIn: parent; text: parent.modelData; color: parent.index ? "#000000" : Theme.fg }
                        MouseArea { anchors.fill: parent; onClicked: { if (parent.index) Tel.order("clear-calls", "", ""); ask.open = false } }
                    }
                }
            }
        }
    }
}
