// One contact: big avatar and name, quick actions, then their data in cards.
import QtQuick
import QtQuick.Controls.Basic
import Contactos

Item {
    id: page
    property string contactId: ""
    readonly property string firstPhone: c && c.phones.length ? c.phones[0].number : ""
    readonly property string firstEmail: c && c.emails.length ? c.emails[0] : ""
    readonly property var c: win.byId(contactId) || null
    readonly property string name: c ? win.fullName(c) : ""

    property bool armed: false
    Timer { id: disarm; interval: 3000; onTriggered: page.armed = false }
    // deleted elsewhere: nothing to show
    onCChanged: if (!c && stack.currentItem === page) stack.pop()

    Rectangle { anchors.fill: parent; color: Theme.bg }

    Flickable {
        anchors.fill: parent
        contentHeight: body.height + 120
        boundsBehavior: Flickable.DragOverBounds

        Column {
            id: body
            width: parent.width
            spacing: 0
            Item { width: 1; height: 80 }
            Avatar { anchors.horizontalCenter: parent.horizontalCenter; name: page.name; photo: page.c && page.c.photo ? page.c.photo : ""; size: 120 }
            Item { width: 1; height: 16 }
            T {
                width: parent.width - 40; x: 20
                horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap
                text: page.name; font.pixelSize: 28; font.weight: Font.DemiBold
            }
            T {
                visible: !!(page.c && page.c.company)
                width: parent.width; horizontalAlignment: Text.AlignHCenter
                text: page.c && page.c.company ? page.c.company : ""
                color: Theme.fgDim; topPadding: 4
            }
            Item { width: 1; height: 24 }

            // quick actions
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 14
                Repeater {
                    model: [
                        { icon: "call", text: "Llamar", ok: page.c && page.c.phones.length > 0 },
                        { icon: "chat", text: "Mensaje", ok: page.c && page.c.phones.length > 0 },
                        { icon: "mail", text: "Correo", ok: page.firstEmail !== "" },
                        { icon: "share", text: "Compartir", ok: true },
                    ]
                    Rectangle {
                        id: act
                        required property var modelData
                        width: 112; height: 78
                        radius: Theme.radius
                        color: actTap.pressed ? Theme.cardPress : Theme.card
                        opacity: modelData.ok ? 1 : 0.35
                        Column {
                            anchors.centerIn: parent
                            spacing: 6
                            Sym { anchors.horizontalCenter: parent.horizontalCenter; text: act.modelData.icon; color: Theme.accent; filled: true }
                            T { anchors.horizontalCenter: parent.horizontalCenter; text: act.modelData.text; font.pixelSize: 12 }
                        }
                        MouseArea {
                            id: actTap
                            anchors.fill: parent
                            enabled: act.modelData.ok
                            onClicked: {
                                switch (act.modelData.icon) {
                                case "call": Book.call(page.firstPhone); break
                                case "chat": Book.message(page.firstPhone); break
                                case "mail": Book.email(page.firstEmail); break
                                case "share": if (Book.share(page.contactId)) win.toast("Tarjeta de " + page.name + " copiada"); break
                                }
                            }
                        }
                    }
                }
            }
            Item { width: 1; height: 24 }

            // phones
            Card {
                visible: page.c && page.c.phones.length > 0
                title: "Teléfonos"
                Repeater {
                    model: page.c ? page.c.phones : []
                    Item {
                        id: phoneRow
                        required property var modelData
                        width: parent.width; height: 64
                        Column {
                            anchors { left: parent.left; leftMargin: 18; verticalCenter: parent.verticalCenter }
                            spacing: 2
                            T { text: modelData.number; font.pixelSize: 17 }
                            T { text: modelData.label; font.pixelSize: 12; color: Theme.fgDim }
                        }
                        Row {
                            anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                            spacing: 4
                            Repeater {
                                model: ["chat", "call"]
                                Rectangle {
                                    required property string modelData
                                    width: 44; height: 44; radius: 22
                                    color: pTap.pressed ? Theme.cardPress : "transparent"
                                    Sym { anchors.centerIn: parent; text: parent.modelData; color: Theme.accent }
                                    MouseArea {
                                        id: pTap; anchors.fill: parent
                                        onClicked: parent.modelData === "call" ? Book.call(phoneRow.modelData.number) : Book.message(phoneRow.modelData.number)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            Card {
                visible: page.firstEmail !== ""
                title: "Correo"
                Repeater {
                    model: page.c ? page.c.emails : []
                    Field {
                        required property string modelData
                        icon: "mail"; value: modelData
                        MouseArea { anchors.fill: parent; onClicked: Book.email(parent.modelData) }
                    }
                }
            }
            Card {
                visible: !!(page.c && page.c.birthday)
                title: "Cumpleaños"
                Field { icon: "cake"; value: page.c && page.c.birthday ? page.c.birthday : "" }
            }
            Card {
                visible: !!(page.c && page.c.address)
                title: "Dirección"
                Field { icon: "location_on"; value: page.c && page.c.address ? page.c.address : "" }
            }
            Card {
                visible: !!(page.c && page.c.notes)
                title: "Notas"
                Field { icon: "notes"; value: page.c && page.c.notes ? page.c.notes : "" }
            }

            Item { width: 1; height: 12 }
            Rectangle {
                x: 16; width: parent.width - 32; height: 54
                radius: Theme.radius
                color: page.armed ? Theme.danger : (delTap.pressed ? Theme.cardPress : Theme.card)
                T { anchors.centerIn: parent; text: page.armed ? "Toca otra vez para eliminar" : "Eliminar contacto"; color: page.armed ? "#000000" : Theme.danger; font.weight: page.armed ? Font.DemiBold : Font.Normal }
                MouseArea {
                    id: delTap; anchors.fill: parent
                    // real data now: a second tap within 3 s deletes
                    onClicked: {
                        if (!page.armed) { page.armed = true; disarm.restart(); return }
                        const n = page.name
                        if (win.remove(page.contactId)) { stack.pop(); win.toast(n + " eliminado") }
                    }
                }
            }
        }
    }

    // top bar: back, favourite, edit (over the content, black behind)
    Rectangle {
        width: parent.width; height: 74
        gradient: Gradient {
            GradientStop { position: 0.6; color: Theme.bg }
            GradientStop { position: 1.0; color: "transparent" }
        }
        RoundBtn { x: 12; y: 14; icon: "arrow_back"; onClicked: stack.pop() }
        Row {
            anchors { right: parent.right; rightMargin: 12 }
            y: 14
            spacing: 4
            RoundBtn {
                icon: "star"; filled: !!(page.c && page.c.favorite)
                tint: page.c && page.c.favorite ? Theme.accent : Theme.fg
                onClicked: win.toggleFavorite(page.contactId)
            }
            RoundBtn { icon: "edit"; onClicked: win.editContact(page.contactId) }
        }
    }

    component Card: Column {
        property string title: ""
        x: 16; width: parent.width - 32
        bottomPadding: 12
        T { text: parent.title; font.pixelSize: 13; font.weight: Font.DemiBold; color: Theme.accent; leftPadding: 6; bottomPadding: 8 }
        Rectangle {
            id: box
            width: parent.width; height: inner.height
            radius: Theme.radius
            color: Theme.card
            Column { id: inner; width: parent.width }
        }
        default property alias content: inner.data
    }
    component Field: Item {
        property string icon: ""
        property string value: ""
        width: parent.width; height: Math.max(56, val.implicitHeight + 24)
        Sym { id: ic; x: 16; anchors.verticalCenter: parent.verticalCenter; text: parent.icon; color: Theme.fgDim }
        T {
            id: val
            anchors { left: ic.right; leftMargin: 14; right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter }
            text: parent.value; wrapMode: Text.Wrap; font.pixelSize: 16
        }
    }
    component RoundBtn: Rectangle {
        property string icon: ""
        property bool filled: false
        property color tint: Theme.fg
        signal clicked()
        width: 48; height: 48; radius: 24
        color: rbTap.pressed ? Theme.cardPress : Theme.card
        Sym { anchors.centerIn: parent; text: parent.icon; filled: parent.filled; color: parent.tint }
        MouseArea { id: rbTap; anchors.fill: parent; onClicked: parent.clicked() }
    }
}
