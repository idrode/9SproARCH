// The conversations, the latest first.
import QtQuick
import QtQuick.Controls.Basic
import Telefono

Item {
    id: page
    property string query: ""
    readonly property var shown: {
        const q = Fmt.plain(query.trim())
        return win.threads.filter(t => q === "" || Fmt.plain(Fmt.who(t)).includes(q) || t.number.includes(q) || Fmt.plain(t.text).includes(q))
    }
    ListView {
        id: list
        anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
        model: page.shown
        clip: true
        bottomMargin: 120
        currentIndex: -1
        header: Column {
            width: list.width
            Item { width: 1; height: 22 }
            T { x: 12; text: "Mensajes"; font.pixelSize: 34; font.weight: Font.Bold }
            Item { width: 1; height: 18 }
            Rectangle {
                x: 6; width: parent.width - 12; height: 48; radius: 24; color: Theme.field
                Sym { id: glass; x: 14; anchors.verticalCenter: parent.verticalCenter; text: "search"; color: Theme.fgDim }
                TextInput {
                    id: search
                    anchors { left: glass.right; leftMargin: 10; right: parent.right; rightMargin: 44; verticalCenter: parent.verticalCenter }
                    font.family: Theme.font; font.pixelSize: 16; color: Theme.fg; clip: true
                    selectionColor: Theme.accent; selectedTextColor: Theme.accentInk
                    onTextChanged: page.query = text
                    T { visible: search.text === ""; text: "Buscar"; color: Theme.fgFaint; font.pixelSize: 16 }
                }
                Sym {
                    anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                    visible: search.text !== ""; text: "close"; color: Theme.fgDim
                    MouseArea { anchors.fill: parent; anchors.margins: -10; onClicked: search.text = "" }
                }
            }
            Item { width: 1; height: 14 }
            T {
                visible: page.shown.length === 0
                width: parent.width; topPadding: 120; horizontalAlignment: Text.AlignHCenter; color: Theme.fgDim
                text: page.query !== "" ? "Nada coincide con «" + page.query + "»" : "Todavía no hay mensajes"
            }
        }
        delegate: Rectangle {
            id: row
            required property var modelData
            readonly property bool fresh: modelData.unread > 0
            width: list.width; height: 80; radius: Theme.radius
            color: tap.pressed ? Theme.cardPress : "transparent"
            Avatar { id: av; x: 10; anchors.verticalCenter: parent.verticalCenter; size: 52; name: Fmt.who(row.modelData); photo: row.modelData.photo || "" }
            T {
                id: time
                anchors { right: parent.right; rightMargin: 14 } y: 18
                text: Fmt.when(row.modelData.time); font.pixelSize: 12; color: row.fresh ? Theme.accent : Theme.fgDim
            }
            T {
                anchors { left: av.right; leftMargin: 14; right: time.left; rightMargin: 10 } y: 15
                text: Fmt.who(row.modelData); font.pixelSize: 17; elide: Text.ElideRight
                font.weight: row.fresh ? Font.Bold : Font.Normal
            }
            T {
                anchors { left: av.right; leftMargin: 14; right: dot.left; rightMargin: 10 } y: 42
                textFormat: Text.PlainText
                text: (row.modelData.status === 3 ? "No enviado: " : row.modelData.incoming ? "" : "Tú: ") + row.modelData.text.replace(/\s+/g, " ")
                font.pixelSize: 14; elide: Text.ElideRight
                color: row.modelData.status === 3 ? Theme.danger : row.fresh ? Theme.fg : Theme.fgDim
            }
            Rectangle {
                id: dot
                anchors { right: parent.right; rightMargin: 14 } y: 42
                width: row.fresh ? Math.max(20, count.implicitWidth + 12) : 0; height: 20; radius: 10; visible: row.fresh
                color: Theme.accent
                T { id: count; anchors.centerIn: parent; text: row.modelData.unread; font.pixelSize: 12; font.weight: Font.Bold; color: Theme.accentInk }
            }
            MouseArea { id: tap; anchors.fill: parent; onClicked: win.openChat(row.modelData.number, "") }
        }
    }
    Rectangle {
        anchors { right: parent.right; rightMargin: 26; bottom: parent.bottom; bottomMargin: 42 }
        width: 64; height: 64; radius: 22; color: Theme.accent
        scale: add.pressed ? 0.9 : 1
        Behavior on scale { NumberAnimation { duration: 120 } }
        Sym { anchors.centerIn: parent; text: "edit_square"; color: Theme.accentInk; font.pixelSize: 28; filled: true }
        MouseArea { id: add; anchors.fill: parent; onClicked: win.write() }
    }
}
