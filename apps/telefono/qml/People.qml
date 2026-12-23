// Contacts with a phone: tap to see their numbers, call or write.
import QtQuick
import QtQuick.Controls.Basic
import Telefono

Item {
    id: page
    property string query: ""
    property string openName: ""
    readonly property var shown: {
        const q = Fmt.plain(query.trim()), d = q.replace(/[^0-9]/g, "")
        return win.people.filter(p => q === "" || Fmt.plain(p.name).includes(q)
                                 || (d.length >= 3 && p.phones.some(n => n.number.replace(/[^0-9]/g, "").includes(d))))
            .sort((a, b) => (b.favorite - a.favorite) || Fmt.plain(a.name).localeCompare(Fmt.plain(b.name), "es"))
    }
    ListView {
        id: list
        anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
        model: page.shown
        clip: true
        bottomMargin: 20
        currentIndex: -1
        header: Column {
            width: list.width
            Item { width: 1; height: 22 }
            Item {
                width: parent.width; height: 44
                T { x: 12; text: "Contactos"; font.pixelSize: 34; font.weight: Font.Bold }
                Sym {
                    anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                    text: "edit"; color: Theme.fgDim
                    MouseArea { anchors.fill: parent; anchors.margins: -12; onClicked: Tel.launch("contacts", "") }
                }
            }
            Item { width: 1; height: 14 }
            Rectangle {
                x: 6; width: parent.width - 12; height: 48; radius: 24; color: Theme.field
                Sym { id: glass; x: 14; anchors.verticalCenter: parent.verticalCenter; text: "search"; color: Theme.fgDim }
                TextInput {
                    id: search
                    anchors { left: glass.right; leftMargin: 10; right: parent.right; rightMargin: 44; verticalCenter: parent.verticalCenter }
                    font.family: Theme.font; font.pixelSize: 16; color: Theme.fg; clip: true
                    selectionColor: Theme.accent; selectedTextColor: Theme.accentInk
                    onTextChanged: page.query = text
                    T { visible: search.text === ""; text: "Buscar por nombre o número"; color: Theme.fgFaint; font.pixelSize: 16 }
                }
                Sym {
                    anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                    visible: search.text !== ""; text: "close"; color: Theme.fgDim
                    MouseArea { anchors.fill: parent; anchors.margins: -10; onClicked: search.text = "" }
                }
            }
            Item { width: 1; height: 12 }
            T {
                visible: page.shown.length === 0
                width: parent.width; topPadding: 100; horizontalAlignment: Text.AlignHCenter; color: Theme.fgDim
                text: page.query !== "" ? "Nadie coincide con «" + page.query + "»" : "Todavía no hay contactos con teléfono"
            }
        }
        delegate: Rectangle {
            id: row
            required property var modelData
            readonly property bool open: page.openName === modelData.name + modelData.phones[0].number
            width: list.width; height: 66 + (open ? modelData.phones.length * 56 + 6 : 0)
            radius: Theme.radius; clip: true
            color: open ? Theme.card : tap.pressed ? Theme.cardPress : "transparent"
            Behavior on height { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
            MouseArea { id: tap; width: parent.width; height: 66; onClicked: page.openName = row.open ? "" : row.modelData.name + row.modelData.phones[0].number }
            Avatar { id: av; x: 10; y: 10; size: 46; name: row.modelData.name; photo: row.modelData.photo || "" }
            T { anchors { left: av.right; leftMargin: 14; right: star.left; rightMargin: 8 } y: 10; height: 46; text: row.modelData.name; font.pixelSize: 17; elide: Text.ElideRight }
            Sym { id: star; anchors.right: parent.right; anchors.rightMargin: 16; y: 21; visible: row.modelData.favorite; text: "star"; filled: true; color: Theme.accent; font.pixelSize: 20 }
            Column {
                y: 66
                visible: row.height > 70
                Repeater {
                    model: row.modelData.phones
                    Item {
                        id: line
                        required property var modelData
                        width: row.width; height: 56
                        Column {
                            x: 70; anchors.verticalCenter: parent.verticalCenter
                            T { text: Fmt.number(line.modelData.number.replace(/ /g, "")); font.pixelSize: 16 }
                            T { text: line.modelData.label || "Teléfono"; font.pixelSize: 12; color: Theme.fgDim }
                        }
                        Row {
                            anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                            spacing: 8
                            Repeater {
                                model: [{ i: "chat_bubble", k: "sms" }, { i: "call", k: "call" }]
                                Rectangle {
                                    required property var modelData
                                    width: 46; height: 46; radius: 23
                                    color: modelData.k === "call" ? Theme.accent : Theme.cardPress
                                    Sym { anchors.centerIn: parent; text: parent.modelData.i; filled: true; font.pixelSize: 21; color: parent.modelData.k === "call" ? Theme.accentInk : Theme.fg }
                                    MouseArea {
                                        anchors.fill: parent
                                        onClicked: parent.modelData.k === "call" ? win.dial(line.modelData.number) : Tel.launch("messages", line.modelData.number)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
