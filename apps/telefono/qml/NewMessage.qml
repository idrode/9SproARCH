// Who to write to: a contact, or a number as typed.
import QtQuick
import QtQuick.Controls.Basic
import Telefono

Item {
    id: page
    property string query: ""
    readonly property string typed: /^[+0-9 ()\-]{3,}$/.test(query.trim()) ? query.trim().replace(/[^0-9+]/g, "") : ""
    readonly property var shown: {
        const q = Fmt.plain(query.trim()), d = q.replace(/[^0-9]/g, "")
        const out = typed !== "" ? [{ name: "Escribir a " + Fmt.number(typed), photo: "", number: typed, label: "" }] : []
        for (const p of win.people.slice().sort((a, b) => (b.favorite - a.favorite) || Fmt.plain(a.name).localeCompare(Fmt.plain(b.name), "es")))
            for (const n of p.phones)
                if (q === "" || Fmt.plain(p.name).includes(q) || (d.length >= 3 && n.number.replace(/[^0-9]/g, "").includes(d)))
                    out.push({ name: p.name, photo: p.photo, number: n.number, label: n.label })
        return out
    }
    function pick(n) { win.openChat(n.replace(/[^0-9+*#]/g, ""), "") }
    Row {
        id: bar
        x: 18; height: 76; spacing: 18
        Sym { height: 76; text: "arrow_back"; MouseArea { anchors.fill: parent; onClicked: stack.pop() } }
        T { height: 76; text: "Mensaje nuevo"; font.pixelSize: 22; font.weight: Font.DemiBold }
    }
    Rectangle {
        id: field
        anchors.top: bar.bottom
        x: 16; width: parent.width - 32; height: 52; radius: 26; color: Theme.field
        T { id: to; x: 18; anchors.verticalCenter: parent.verticalCenter; text: "Para"; color: Theme.fgDim }
        TextInput {
            id: input
            anchors { left: to.right; leftMargin: 12; right: parent.right; rightMargin: 18; verticalCenter: parent.verticalCenter }
            focus: true; clip: true
            font.family: Theme.font; font.pixelSize: 17; color: Theme.fg
            selectionColor: Theme.accent; selectedTextColor: Theme.accentInk
            onTextChanged: page.query = text
            onAccepted: if (page.shown.length) page.pick(page.shown[0].number)
            T { visible: input.text === ""; text: "Nombre o número"; color: Theme.fgFaint; font.pixelSize: 17 }
        }
    }
    Component.onCompleted: input.forceActiveFocus()
    ListView {
        id: list
        anchors { top: field.bottom; topMargin: 12; left: parent.left; leftMargin: 10; right: parent.right; rightMargin: 10; bottom: parent.bottom }
        model: page.shown; clip: true; currentIndex: -1
        delegate: Rectangle {
            id: row
            required property var modelData
            width: list.width; height: 66; radius: Theme.radius
            color: tap.pressed ? Theme.cardPress : "transparent"
            Avatar { id: av; x: 10; anchors.verticalCenter: parent.verticalCenter; size: 44; name: row.modelData.label === "" && row.modelData.photo === "" && page.typed !== "" ? "#" : row.modelData.name; photo: row.modelData.photo || "" }
            Column {
                anchors { left: av.right; leftMargin: 14; right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                T { width: parent.width; text: row.modelData.name; font.pixelSize: 17; elide: Text.ElideRight }
                T { visible: row.modelData.number !== page.typed; text: Fmt.number(row.modelData.number.replace(/ /g, "")) + (row.modelData.label ? "  ·  " + row.modelData.label : ""); font.pixelSize: 13; color: Theme.fgDim }
            }
            MouseArea { id: tap; anchors.fill: parent; onClicked: page.pick(row.modelData.number) }
        }
    }
}
