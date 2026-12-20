// Contactos: the phone's address book. The data comes from Book (Rust,
// src/book.rs): evolution-data-server's address book, the same one GNOME
// Contacts, Calls and Chatty use. Pages: the list, a contact, the form.
import QtQuick
import QtQuick.Window
import QtQuick.Controls.Basic
import Contactos

Window {
    id: win
    width: 558; height: 1240
    visible: true
    color: Theme.bg
    title: "Contactos"

    // ── Data ────────────────────────────────────────────────────────────
    property var all: []
    function reload() {
        try { all = JSON.parse(Book.contacts()) } catch (e) { all = [] }
    }
    Connections { target: Book; function onRevisionChanged() { win.reload() } }
    Component.onCompleted: {
        reload()
        // for tests without a finger: --test-edit, --test-picker, --test-crop=URL
        for (const a of Qt.application.arguments) {
            if (a === "--test-edit") newContact()
            else if (a === "--test-picker") { newContact(); pickPhoto(stack.currentItem) }
            else if (a.startsWith("--test-crop=")) { newContact(); cropPhoto(stack.currentItem, a.slice(12)) }
            else if (a.startsWith("--test-cropped=")) {
                newContact()
                stack.currentItem.first = "Prueba"
                stack.currentItem.photoNew = { path: a.slice(15), x: 0.3, y: 0, size: 0.5 }
            }
        }
    }
    // another program may have changed the book meanwhile
    onActiveChanged: if (active) Book.refresh()

    function fullName(c) {
        const n = ((c.first || "") + " " + (c.last || "")).trim()
        return n !== "" ? n : (c.full || (c.phones.length ? c.phones[0].number : "?"))
    }
    // section letter: no accents, Ñ apart
    function letterOf(c) {
        const ch = fullName(c).charAt(0).toUpperCase()
        if (ch === "Ñ") return "Ñ"
        const base = ch.normalize("NFD").replace(/[\u0300-\u036f]/g, "")
        return /[A-Z]/.test(base) ? base : "#"
    }
    function sortKey(c) {
        return fullName(c).toLowerCase().normalize("NFD").replace(/[\u0300-\u036f]/g, "")
    }
    function byId(uid) { return all.find(c => c.uid === uid) }
    // returns the uid ("" if it failed: Book.error says why)
    function save(c) { return Book.save(JSON.stringify(c)) }
    function remove(uid) { return Book.remove(uid) }
    function toggleFavorite(uid) {
        const c = byId(uid)
        if (c) save(Object.assign({}, c, { favorite: !c.favorite }))
    }

    // a short message at the bottom
    function toast(t) { toastText.text = t; toastBox.opacity = 1; toastTimer.restart() }
    Connections { target: Book; function onErrorChanged() { if (Book.error !== "") win.toast(Book.error) } }

    // ── Pages ───────────────────────────────────────────────────────────
    StackView {
        id: stack
        anchors.fill: parent
        focus: true
        initialItem: listPage
        // slide like Android: in from the right, out to the right
        pushEnter: Transition { NumberAnimation { property: "x"; from: stack.width; to: 0; duration: 260; easing.type: Easing.OutCubic } }
        pushExit: Transition { NumberAnimation { property: "x"; from: 0; to: -stack.width * 0.25; duration: 260; easing.type: Easing.OutCubic } }
        popEnter: Transition { NumberAnimation { property: "x"; from: -stack.width * 0.25; to: 0; duration: 260; easing.type: Easing.OutCubic } }
        popExit: Transition { NumberAnimation { property: "x"; from: 0; to: stack.width; duration: 260; easing.type: Easing.OutCubic } }
    }
    // the shell's back gesture sends XF86Back
    Shortcut { sequences: ["Back", "Esc"]; onActivated: if (stack.depth > 1) stack.pop() }

    Component { id: listPage; ListPage {} }
    Component { id: detailPage; DetailPage {} }
    Component { id: editPage; EditPage {} }
    Component { id: photoPicker; PhotoPicker {} }
    Component { id: photoCrop; PhotoCrop {} }

    function openContact(uid) { stack.push(detailPage, { contactId: uid }) }
    function editContact(uid) { stack.push(editPage, { contactId: uid }) }
    function newContact() { stack.push(editPage, { contactId: "" }) }
    function pickPhoto(form) { stack.push(photoPicker, { target: form }) }
    function cropPhoto(form, url) { stack.push(photoCrop, { target: form, source: url }) }

    Rectangle {
        id: toastBox
        anchors { bottom: parent.bottom; bottomMargin: 40; horizontalCenter: parent.horizontalCenter }
        width: Math.min(parent.width - 40, toastText.implicitWidth + 40); height: toastText.implicitHeight + 24
        radius: 22
        color: "#2c2c30"
        opacity: 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: 200 } }
        T {
            id: toastText
            anchors.centerIn: parent
            width: Math.min(implicitWidth, win.width - 80)
            wrapMode: Text.Wrap; horizontalAlignment: Text.AlignHCenter
            font.pixelSize: 14
        }
        Timer { id: toastTimer; interval: 2600; onTriggered: toastBox.opacity = 0 }
    }
}
