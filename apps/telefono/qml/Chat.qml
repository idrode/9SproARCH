// One conversation.
import QtQuick
import QtQuick.Controls.Basic
import Telefono

Item {
    id: page
    property string number: ""
    property string key: ""
    readonly property var person: win.people.length ? win.nameOf(number) : null
    readonly property string who: person ? person.name : Fmt.number(number)
    // senders with letters take no answer
    readonly property bool canAnswer: !/[a-zA-Z]/.test(number)
    property var rows: []
    property int menuId: -1
    property bool wipe: false

    function load() {
        const all = Fmt.parse(Tel.get("messages", key), [])
        rows = all.reverse()            // the list goes from the bottom up
        if (win.active) Tel.order("read", key, "")
    }
    readonly property int revision: win.revision
    onRevisionChanged: load()
    Component.onCompleted: { load(); input.text = win.drafts[key] || "" }

    function send() {
        const t = input.text.trim()
        if (t === "") return
        if (!win.st.service) { toast.show(win.st.locked ? "La SIM está bloqueada" : "Sin servicio: no se puede enviar"); return }
        Tel.order("send", number, t)
        input.text = ""
        list.positionViewAtBeginning()
    }
    function html(t) {
        const e = t.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;")
        return e.replace(/https?:\/\/[^\s<]+[^\s<.,;:)]/g, u => "<a href=\"" + u + "\">" + u + "</a>").replace(/\n/g, "<br>")
    }
    // the code of a bank or a login: 4 to 8 digits, in a message that says so
    function code(t) {
        if (!/c[oó]digo|clave|code|pin|otp|contrase/i.test(t)) return ""
        const m = t.match(/(?:^|[^\d.,+])(\d{4,8})(?![\d,]|\.\d)/)
        return m ? m[1] : ""
    }

    Rectangle {
        id: bar
        width: parent.width; height: 76; z: 2; color: Theme.bg
        Sym {
            x: 18; anchors.verticalCenter: parent.verticalCenter; text: "arrow_back"
            MouseArea { anchors.fill: parent; anchors.margins: -14; onClicked: stack.pop() }
        }
        Avatar { id: av; x: 58; anchors.verticalCenter: parent.verticalCenter; size: 42; name: page.who; photo: page.person ? page.person.photo || "" : "" }
        Column {
            anchors { left: av.right; leftMargin: 12; right: tools.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
            T { width: parent.width; text: page.who; font.pixelSize: 18; font.weight: Font.DemiBold; elide: Text.ElideRight }
            T { visible: page.person !== null; text: Fmt.number(page.number); font.pixelSize: 12; color: Theme.fgDim }
        }
        Row {
            id: tools
            anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
            spacing: 22
            Sym { visible: page.canAnswer; text: "call"; filled: true; color: Theme.accent
                MouseArea { anchors.fill: parent; anchors.margins: -10; onClicked: Tel.launch("phone", page.number) } }
            Sym { text: page.wipe ? "delete_forever" : "delete"; color: page.wipe ? Theme.danger : Theme.fgDim
                MouseArea {
                    anchors.fill: parent; anchors.margins: -10
                    onClicked: {
                        if (page.wipe) { Tel.order("delete-thread", page.key, ""); stack.pop() }
                        else { page.wipe = true; unwipe.restart(); toast.show("Toca otra vez para borrar la conversación") }
                    }
                }
                Timer { id: unwipe; interval: 3000; onTriggered: page.wipe = false }
            }
        }
    }

    ListView {
        id: list
        anchors { top: bar.bottom; left: parent.left; right: parent.right; bottom: compose.top }
        model: page.rows
        verticalLayoutDirection: ListView.BottomToTop
        clip: true
        spacing: 4
        topMargin: 10; bottomMargin: 10
        delegate: Column {
            id: item
            required property var modelData
            required property int index
            readonly property var older: page.rows[index + 1] || null
            readonly property bool mine: !modelData.incoming
            readonly property string code: modelData.incoming ? page.code(modelData.text) : ""
            width: list.width
            T {
                visible: !item.older || Fmt.day(item.older.time) !== Fmt.day(item.modelData.time)
                anchors.horizontalCenter: parent.horizontalCenter
                topPadding: 16; bottomPadding: 10
                text: Fmt.day(item.modelData.time); font.pixelSize: 12; color: Theme.fgDim
            }
            Rectangle {
                x: item.mine ? parent.width - width - 14 : 14
                width: Math.min(list.width * 0.78, words.implicitWidth + 28); height: words.height + 20
                radius: 20
                color: item.mine ? Theme.accent : Theme.card
                opacity: item.modelData.status === 1 ? 0.6 : 1
                T {
                    id: words
                    x: 14; y: 10
                    width: Math.min(implicitWidth, list.width * 0.78 - 28)
                    wrapMode: Text.Wrap; textFormat: Text.StyledText
                    text: page.html(item.modelData.text); font.pixelSize: 16; lineHeight: 1.12
                    color: item.mine ? Theme.accentInk : Theme.fg
                    linkColor: item.mine ? Theme.accentInk : Theme.accent
                }
                MouseArea {
                    anchors.fill: parent
                    onClicked: m => {
                        const l = words.linkAt(m.x - words.x, m.y - words.y)
                        if (item.modelData.status === 3) Tel.order("retry", String(item.modelData.id), "")
                        else if (l) Tel.launch("web", l)
                        else page.menuId = -1
                    }
                    onPressAndHold: page.menuId = page.menuId === item.modelData.id ? -1 : item.modelData.id
                }
            }
            T {
                x: item.mine ? parent.width - width - 18 : 18
                topPadding: 3; bottomPadding: 4; font.pixelSize: 11
                visible: item.index === 0 || item.modelData.status === 1 || item.modelData.status === 3
                         || page.rows[item.index - 1].time - item.modelData.time > 600 || page.rows[item.index - 1].incoming !== item.modelData.incoming
                text: item.modelData.status === 3 ? "No enviado. Toca para reintentar" : item.modelData.status === 1 ? "Enviando…" : Fmt.hour(item.modelData.time)
                color: item.modelData.status === 3 ? Theme.danger : Theme.fgDim
            }
            Row {
                x: item.mine ? parent.width - width - 14 : 14
                topPadding: 4; bottomPadding: 8; spacing: 8
                visible: item.code !== "" || page.menuId === item.modelData.id
                Repeater {
                    model: (item.code !== "" ? [{ i: "password", t: "Copiar " + item.code, k: "code" }] : [])
                        .concat(page.menuId === item.modelData.id ? [{ i: "content_copy", t: "Copiar", k: "copy" }, { i: "delete", t: "Borrar", k: "del" }] : [])
                    Rectangle {
                        required property var modelData
                        width: inside.implicitWidth + 28; height: 40; radius: 20; color: Theme.cardPress
                        Row {
                            id: inside; anchors.centerIn: parent; spacing: 7
                            Sym { text: parent.parent.modelData.i; font.pixelSize: 18; color: Theme.accent }
                            T { text: parent.parent.modelData.t; font.pixelSize: 14; height: 22 }
                        }
                        MouseArea {
                            anchors.fill: parent
                            onClicked: {
                                const k = parent.modelData.k
                                if (k === "del") Tel.order("delete-message", String(item.modelData.id), "")
                                else { Tel.copy(k === "code" ? item.code : item.modelData.text); toast.show("Copiado") }
                                page.menuId = -1
                            }
                        }
                    }
                }
            }
        }
    }

    Item {
        id: compose
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        height: page.canAnswer ? box.height + 26 : 60
        T { visible: !page.canAnswer; anchors.centerIn: parent; text: "Este remitente no admite respuestas"; color: Theme.fgDim; font.pixelSize: 13 }
        Rectangle {
            id: box
            visible: page.canAnswer
            anchors { left: parent.left; leftMargin: 14; right: go.left; rightMargin: 10; bottom: parent.bottom; bottomMargin: 16 }
            height: Math.min(170, Math.max(50, input.implicitHeight + 26)); radius: 25; color: Theme.field
            Flickable {
                id: flick
                anchors { fill: parent; leftMargin: 18; rightMargin: 18; topMargin: 13; bottomMargin: 13 }
                clip: true; contentHeight: input.implicitHeight
                TextEdit {
                    id: input
                    width: flick.width; height: Math.max(flick.height, implicitHeight)
                    wrapMode: TextEdit.Wrap; textFormat: TextEdit.PlainText
                    font.family: Theme.font; font.pixelSize: 17; color: Theme.fg
                    selectionColor: Theme.accent; selectedTextColor: Theme.accentInk
                    onTextChanged: win.drafts[page.key] = text
                    onCursorRectangleChanged: {
                        const r = cursorRectangle
                        if (r.y < flick.contentY) flick.contentY = r.y
                        else if (r.y + r.height > flick.contentY + flick.height) flick.contentY = r.y + r.height - flick.height
                    }
                    T { visible: input.text === ""; text: "Mensaje SMS"; color: Theme.fgFaint; font.pixelSize: 17 }
                }
            }
        }
        // how many SMS it takes (one with an ñ-free alphabet: 160; otherwise 70)
        T {
            readonly property bool wide: /[^\n\r -_a-z{|}~€ñÑ¿¡éàèìòùÇäöüÄÖÜß£¥§åÅæÆøØÉ]/.test(input.text) || /[`]/.test(input.text)
            readonly property int parts: input.text.length <= (wide ? 70 : 160) ? 1 : Math.ceil(input.text.length / (wide ? 67 : 153))
            anchors { right: box.right; rightMargin: 14; bottom: box.top; bottomMargin: -2 }
            visible: page.canAnswer && parts > 1
            text: parts + " SMS"; font.pixelSize: 11; color: Theme.fgDim
        }
        Rectangle {
            id: go
            visible: page.canAnswer
            anchors { right: parent.right; rightMargin: 14; bottom: parent.bottom; bottomMargin: 16 }
            width: 50; height: 50; radius: 25
            color: input.text.trim() !== "" ? Theme.accent : Theme.card
            scale: goTap.pressed ? 0.9 : 1
            Behavior on scale { NumberAnimation { duration: 110 } }
            Sym { anchors.centerIn: parent; text: "arrow_upward"; color: input.text.trim() !== "" ? Theme.accentInk : Theme.fgFaint }
            MouseArea { id: goTap; anchors.fill: parent; onClicked: page.send() }
        }
    }
}
