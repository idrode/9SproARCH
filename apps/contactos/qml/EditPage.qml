// New contact or edit one: name, phones (several), mail, company,
// birthday, address, notes. Guardar keeps it (in memory, mock-up).
import QtQuick
import QtQuick.Controls.Basic
import Contactos

Item {
    id: page
    property string contactId: ""               // "": new
    readonly property var orig: contactId ? win.byId(contactId) : null

    // the form's values
    property string first: orig ? orig.first : ""
    property string last: orig ? (orig.last || "") : ""
    property var phones: orig && orig.phones.length ? orig.phones.map(p => Object.assign({}, p)) : [{ label: "Móvil", number: "" }]
    property string email: orig && orig.emails.length ? orig.emails[0] : ""
    property string company: orig ? (orig.company || "") : ""
    property string birthday: orig ? (orig.bday || "") : ""
    property string address: orig ? (orig.address || "") : ""
    property string notes: orig ? (orig.notes || "") : ""
    readonly property bool canSave: !busy && ((first + last).trim() !== "" || phones.some(p => p.number.trim() !== ""))
    readonly property var labels: ["Móvil", "Casa", "Trabajo", "Otro"]
    property bool busy: false
    // photo: a new one chosen ({ path, x, y, size }, set by PhotoCrop) or the old one taken away
    property var photoNew: null
    property bool photoRemove: false
    readonly property string photoShown: photoNew ? photoNew.path : (photoRemove || !orig ? "" : (orig.photo || ""))

    function save() {
        busy = true
        const emails = orig ? orig.emails.slice(1) : []        // extra ones kept as they are
        if (email.trim() !== "") emails.unshift(email.trim())
        const c = Object.assign({}, orig || { uid: "", favorite: false }, {
            first: first.trim() || (last.trim() ? "" : (phones.find(p => p.number.trim()) || { number: "" }).number),
            last: last.trim(),
            phones: phones.filter(p => p.number.trim() !== "").map(p => ({ label: p.label, number: p.number.trim() })),
            emails: emails, company: company.trim(), bday: birthday.trim(),
            address: address.trim(), notes: notes.trim(),
            photoNew: photoNew, photoRemove: photoRemove,
        })
        const uid = win.save(c)
        busy = false
        if (uid === "") return                                   // Book.error shows as a toast
        stack.pop()
        if (!contactId) win.openContact(uid)
        win.toast("Guardado")
    }

    Rectangle { anchors.fill: parent; color: Theme.bg }

    Flickable {
        id: flick
        anchors { fill: parent; topMargin: 76 }
        contentHeight: form.height + 420           // room for the keyboard
        clip: true
        boundsBehavior: Flickable.DragOverBounds

        Column {
            id: form
            x: 16; width: parent.width - 32
            spacing: 14

            // the photo: tap to choose one from the files
            Item {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 104; height: 104
                Avatar {
                    anchors.centerIn: parent
                    name: (page.first + " " + page.last).trim() || "?"
                    photo: page.photoShown
                    crop: page.photoNew
                    size: 104
                    scale: avTap.pressed ? 0.94 : 1
                    Behavior on scale { NumberAnimation { duration: 100 } }
                }
                Rectangle {
                    anchors { right: parent.right; bottom: parent.bottom }
                    width: 36; height: 36; radius: 18
                    color: Theme.accent
                    border.width: 3; border.color: Theme.bg
                    Sym { anchors.centerIn: parent; text: "photo_camera"; filled: true; color: Theme.accentInk; font.pixelSize: 18 }
                }
                MouseArea { id: avTap; anchors.fill: parent; onClicked: win.pickPhoto(page) }
            }
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 8
                Rectangle {
                    width: pickText.implicitWidth + 28; height: 36; radius: 18
                    color: pickTap.pressed ? Theme.cardPress : "transparent"
                    T { id: pickText; anchors.centerIn: parent; text: page.photoShown ? "Cambiar foto" : "Añadir foto"; color: Theme.accent; font.pixelSize: 14 }
                    MouseArea { id: pickTap; anchors.fill: parent; onClicked: win.pickPhoto(page) }
                }
                Rectangle {
                    visible: page.photoShown !== ""
                    width: delText.implicitWidth + 28; height: 36; radius: 18
                    color: delPhoto.pressed ? Theme.cardPress : "transparent"
                    T { id: delText; anchors.centerIn: parent; text: "Quitar foto"; color: Theme.danger; font.pixelSize: 14 }
                    MouseArea { id: delPhoto; anchors.fill: parent; onClicked: { page.photoNew = null; page.photoRemove = true } }
                }
            }

            Input { icon: "person"; hint: "Nombre"; text: page.first; onEdited: v => page.first = v }
            Input { icon: ""; hint: "Apellidos"; text: page.last; onEdited: v => page.last = v }

            // phones: each with its label; + adds another
            Repeater {
                model: page.phones.length
                Row {
                    required property int index
                    width: form.width
                    spacing: 8
                    Rectangle {
                        width: 100; height: 56; radius: 16
                        color: lblTap.pressed ? Theme.cardPress : Theme.field
                        T { anchors.centerIn: parent; text: page.phones[index].label; font.pixelSize: 14; color: Theme.accent }
                        // tap: next label
                        MouseArea {
                            id: lblTap; anchors.fill: parent
                            onClicked: {
                                const l = page.phones.slice()
                                const i = page.labels.indexOf(l[index].label)
                                l[index] = Object.assign({}, l[index], { label: page.labels[(i + 1) % page.labels.length] })
                                page.phones = l
                            }
                        }
                    }
                    Input {
                        width: form.width - 108
                        icon: "call"; hint: "Teléfono"; numeric: true
                        text: page.phones[index].number
                        onEdited: v => { const l = page.phones.slice(); l[index] = Object.assign({}, l[index], { number: v }); page.phones = l }
                    }
                }
            }
            Rectangle {
                width: addRow.width + 32; height: 44; radius: 22
                color: addPhone.pressed ? Theme.cardPress : "transparent"
                border.width: 1; border.color: Theme.line
                Row {
                    id: addRow
                    anchors.centerIn: parent
                    spacing: 6
                    Sym { text: "add"; color: Theme.accent; font.pixelSize: 20 }
                    T { text: "Añadir teléfono"; color: Theme.accent; font.pixelSize: 14 }
                }
                MouseArea { id: addPhone; anchors.fill: parent; onClicked: page.phones = page.phones.concat([{ label: "Móvil", number: "" }]) }
            }

            Input { icon: "mail"; hint: "Correo"; text: page.email; onEdited: v => page.email = v }
            Input { icon: "work"; hint: "Empresa"; text: page.company; onEdited: v => page.company = v }
            Input { icon: "cake"; hint: "Cumpleaños (dd/mm/aaaa)"; text: page.birthday; onEdited: v => page.birthday = v }
            Input { icon: "location_on"; hint: "Dirección"; text: page.address; onEdited: v => page.address = v }
            Input { icon: "notes"; hint: "Notas"; text: page.notes; onEdited: v => page.notes = v }
        }
    }

    // top bar: cancel, title, save
    Item {
        width: parent.width; height: 76
        Rectangle {
            x: 12; y: 14; width: 48; height: 48; radius: 24
            color: cancelTap.pressed ? Theme.cardPress : Theme.card
            Sym { anchors.centerIn: parent; text: "close" }
            MouseArea { id: cancelTap; anchors.fill: parent; onClicked: stack.pop() }
        }
        T {
            anchors.horizontalCenter: parent.horizontalCenter; y: 14; height: 48
            text: page.contactId ? "Editar" : "Nuevo contacto"
            font.pixelSize: 18; font.weight: Font.DemiBold
        }
        Rectangle {
            anchors.right: parent.right; anchors.rightMargin: 12; y: 14
            width: 108; height: 48; radius: 24
            color: page.canSave ? (saveTap.pressed ? "#00d99c" : Theme.accent) : Theme.card
            T { anchors.centerIn: parent; text: "Guardar"; font.weight: Font.DemiBold; color: page.canSave ? Theme.accentInk : Theme.fgFaint }
            MouseArea { id: saveTap; anchors.fill: parent; enabled: page.canSave; onClicked: page.save() }
        }
    }

    component Input: Rectangle {
        id: inp
        property string icon: ""
        property string hint: ""
        property string text: ""
        property bool numeric: false
        signal edited(string v)
        width: form.width; height: 56
        radius: 16
        color: Theme.field
        border.width: edit.activeFocus ? 1 : 0
        border.color: Theme.accent
        Sym { id: ic; x: 14; anchors.verticalCenter: parent.verticalCenter; text: inp.icon; color: Theme.fgDim; visible: inp.icon !== "" }
        TextInput {
            id: edit
            anchors { left: parent.left; leftMargin: inp.icon !== "" ? 50 : 50; right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
            font.family: Theme.font; font.pixelSize: 16
            color: Theme.fg
            selectionColor: Theme.accent; selectedTextColor: Theme.accentInk
            inputMethodHints: inp.numeric ? Qt.ImhDialableCharactersOnly : Qt.ImhNone
            text: inp.text
            onTextEdited: inp.edited(text)
            T { visible: edit.text === ""; text: inp.hint; color: Theme.fgFaint; font.pixelSize: 16 }
        }
        MouseArea { anchors.fill: parent; onClicked: edit.forceActiveFocus(); z: -1 }
    }
}
