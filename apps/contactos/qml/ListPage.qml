// The list: title, search, favourites, everyone by letter, the letter bar
// on the right to jump, and the + to add.
import QtQuick
import QtQuick.Controls.Basic
import Contactos

Item {
    id: page

    property string query: ""
    readonly property var shown: {
        const q = query.trim().toLowerCase().normalize("NFD").replace(/[\u0300-\u036f]/g, "")
        const digits = q.replace(/[^0-9+]/g, "")
        return win.all.filter(c => {
            if (q === "") return true
            if (win.sortKey(c).includes(q)) return true
            if ((c.company || "").toLowerCase().includes(q)) return true
            return digits.length >= 3 && c.phones.some(p => p.number.replace(/[^0-9+]/g, "").includes(digits))
        }).sort((a, b) => win.sortKey(a).localeCompare(win.sortKey(b), "es"))
    }
    readonly property var favorites: win.all.filter(c => c.favorite)
                                         .sort((a, b) => win.sortKey(a).localeCompare(win.sortKey(b), "es"))
    // a ListModel (sections need roles), filled again when the list changes
    ListModel { id: model }
    property string _lastQuery: ""
    onShownChanged: {
        // keep the scroll when only the data changed (back from a contact)
        const y = list.contentY
        const same = query === _lastQuery
        _lastQuery = query
        model.clear()
        for (const c of shown)
            model.append({ cid: c.uid, name: win.fullName(c), letter: win.letterOf(c), photo: c.photo || "",
                           sub: c.company || (c.phones.length ? c.phones[0].number : "") })
        if (same) list.contentY = y
    }
    readonly property var letters: {
        const out = []
        for (const c of shown) { const l = win.letterOf(c); if (!out.includes(l)) out.push(l) }
        return out
    }

    ListView {
        id: list
        anchors.fill: parent
        anchors.rightMargin: 26
        model: model
        clip: true
        currentIndex: -1                 // no current row: it would scroll the title away
        Component.onCompleted: Qt.callLater(positionViewAtBeginning)
        bottomMargin: 120
        boundsBehavior: Flickable.DragOverBounds

        header: Column {
            width: list.width
            spacing: 0
            Item { width: 1; height: 22 }
            T {
                x: 22
                text: "Contactos"
                font.pixelSize: 34
                font.weight: Font.Bold
            }
            T {
                x: 22
                text: win.all.length === 1 ? "1 contacto" : win.all.length + " contactos"
                font.pixelSize: 14
                color: Theme.fgDim
                topPadding: 4
            }
            Item { width: 1; height: 18 }
            // search
            Rectangle {
                x: 16; width: parent.width - 32 + 26 - 10; height: 48
                radius: 24
                color: Theme.field
                Sym { id: searchIcon; x: 14; anchors.verticalCenter: parent.verticalCenter; text: "search"; color: Theme.fgDim }
                TextInput {
                    id: search
                    anchors { left: searchIcon.right; leftMargin: 10; right: clearBtn.left; verticalCenter: parent.verticalCenter }
                    font.family: Theme.font; font.pixelSize: 16
                    color: Theme.fg
                    selectionColor: Theme.accent; selectedTextColor: Theme.accentInk
                    onTextChanged: page.query = text
                    T { visible: search.text === ""; text: "Buscar por nombre o número"; color: Theme.fgFaint; font.pixelSize: 16 }
                }
                Sym {
                    id: clearBtn
                    anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                    visible: search.text !== ""
                    text: "close"; color: Theme.fgDim
                    MouseArea { anchors.fill: parent; anchors.margins: -10; onClicked: search.text = "" }
                }
            }
            Item { width: 1; height: 20 }
            // favourites
            Column {
                visible: page.favorites.length > 0 && page.query === ""
                width: parent.width
                spacing: 12
                T { x: 22; text: "Favoritos"; font.pixelSize: 13; font.weight: Font.DemiBold; color: Theme.accent }
                ListView {
                    width: parent.width; height: 96
                    orientation: ListView.Horizontal
                    leftMargin: 16; rightMargin: 16
                    spacing: 6
                    model: page.favorites
                    delegate: Item {
                        required property var modelData
                        width: 78; height: 96
                        Column {
                            anchors.horizontalCenter: parent.horizontalCenter
                            spacing: 8
                            scale: favTap.pressed ? 0.92 : 1
                            Behavior on scale { NumberAnimation { duration: 120 } }
                            Avatar { anchors.horizontalCenter: parent.horizontalCenter; name: win.fullName(modelData); photo: modelData.photo || ""; size: 62 }
                            T {
                                width: 76; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
                                text: modelData.first || win.fullName(modelData); font.pixelSize: 12
                            }
                        }
                        MouseArea { id: favTap; anchors.fill: parent; onClicked: win.openContact(modelData.uid) }
                    }
                }
                Item { width: 1; height: 4 }
            }
            T {
                visible: page.shown.length === 0
                x: 22; topPadding: 30
                text: page.query !== "" ? "Nadie coincide con «" + page.query + "»"
                      : (Book.error !== "" ? Book.error : "Todavía no hay contactos")
                color: Theme.fgDim
            }
        }

        section.property: "letter"
        section.delegate: Item {
            required property string section
            width: list.width; height: 40
            T {
                x: 22; anchors.bottom: parent.bottom; anchors.bottomMargin: 6
                text: parent.section
                font.pixelSize: 14; font.weight: Font.Bold
                color: Theme.accent
            }
        }

        delegate: Rectangle {
            id: row
            required property string cid
            required property string name
            required property string sub
            required property string photo
            width: list.width; height: 68
            color: tap.pressed ? Theme.cardPress : "transparent"
            Behavior on color { ColorAnimation { duration: 120 } }
            Avatar { id: av; x: 18; anchors.verticalCenter: parent.verticalCenter; name: row.name; photo: row.photo; size: 46 }
            Column {
                anchors { left: av.right; leftMargin: 14; right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                spacing: 3
                T { width: parent.width; text: row.name; font.pixelSize: 17; elide: Text.ElideRight }
                T { width: parent.width; text: row.sub; font.pixelSize: 13; color: Theme.fgDim; elide: Text.ElideRight; visible: text !== "" }
            }
            MouseArea { id: tap; anchors.fill: parent; onClicked: win.openContact(row.cid) }
        }
    }

    // letter bar: touch or slide to jump; the letter shows big meanwhile
    Item {
        id: bar
        anchors { right: parent.right; rightMargin: 2; verticalCenter: parent.verticalCenter; verticalCenterOffset: 40 }
        width: 24; height: letterCol.height
        visible: page.letters.length > 4
        Column {
            id: letterCol
            Repeater {
                model: page.letters
                T {
                    required property string modelData
                    width: 24; height: Math.min(26, 760 / Math.max(1, page.letters.length))
                    horizontalAlignment: Text.AlignHCenter
                    text: modelData
                    font.pixelSize: 11; font.weight: Font.DemiBold
                    color: barTouch.pressed && barTouch.current === modelData ? Theme.accent : Theme.fgDim
                }
            }
        }
        MouseArea {
            id: barTouch
            anchors.fill: parent; anchors.leftMargin: -14
            property string current: ""
            preventStealing: true
            function jump(y) {
                const i = Math.max(0, Math.min(page.letters.length - 1, Math.floor(y / (height / page.letters.length))))
                const l = page.letters[i]
                if (l === current) return
                current = l
                for (let k = 0; k < model.count; k++)
                    if (model.get(k).letter === l) { list.positionViewAtIndex(k, ListView.Beginning); break }
            }
            onPressed: m => jump(m.y)
            onPositionChanged: m => jump(m.y)
            onReleased: current = ""
        }
    }
    Rectangle {
        visible: barTouch.pressed && barTouch.current !== ""
        anchors.centerIn: parent
        width: 96; height: 96; radius: 48
        color: Theme.card
        T { anchors.centerIn: parent; text: barTouch.current; font.pixelSize: 44; font.weight: Font.Bold; color: Theme.accent }
    }

    // add
    Rectangle {
        anchors { right: parent.right; rightMargin: 26; bottom: parent.bottom; bottomMargin: 42 }
        width: 64; height: 64; radius: 22
        color: Theme.accent
        scale: addTap.pressed ? 0.9 : 1
        Behavior on scale { NumberAnimation { duration: 120 } }
        Sym { anchors.centerIn: parent; text: "person_add"; color: Theme.accentInk; font.pixelSize: 28; filled: true }
        MouseArea { id: addTap; anchors.fill: parent; onClicked: win.newContact() }
    }
}
