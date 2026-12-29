// The user's own panel, grown out of the profile picture of the quick
// settings' last row (GrowPanel.qml): the picture, the name and the number
// (hidden until tapped), a QR code others scan to keep the contact, what
// comes next in the calendar (Events.qml) and the notifications not seen to
// (Notifs.qml). The pencil: change the name, the number and the picture
// (Profile.qml). While typing it goes up, over the on-screen keyboard.
import Quickshell
import Quickshell.Io
import QtQuick
import "qr.js" as QR

GrowPanel {
    id: pp
    spacing: 10

    signal leave()                  // close the quick settings too
    property bool editing: false
    property bool showPhone: false
    property var qrCode: null
    property var images: []

    // ── Typing ──────────────────────────────────────────────────────────
    property bool typing: false     // QuickPanel gives the layer the keys
    property bool typedHere: false
    lift: typing && Status.keyboardShown ? 372 : 0
    function startTyping(field) {
        typing = true
        field.forceActiveFocus()
        if (!Status.keyboardShown) { Status.setKeyboard(true); typedHere = true }
    }
    function stopTyping() {
        if (typedHere && Status.keyboardShown) Status.setKeyboard(false)
        typing = false; typedHere = false
        nameField.input.focus = false; phoneField.input.focus = false
    }

    onIsOpenChanged: { stopTyping(); editing = false; showPhone = false; qrCode = null }
    function back() { if (editing) stopEditing(); else close() }
    function edit() {
        nameField.input.text = Profile.name
        phoneField.input.text = Profile.phone
        showPhone = false; qrCode = null
        finder.running = true
        editing = true
    }
    function stopEditing() { stopTyping(); editing = false }
    function saveEdit() { Profile.save(nameField.input.text, phoneField.input.text); stopEditing() }

    // ── What comes next ─────────────────────────────────────────────────
    readonly property var next: {
        const now = Status.now.getTime()
        return Events.events.filter(e => e.at >= now - 60000).slice(0, 3)
    }
    function dayOf(ms) {
        const d = new Date(ms), a = new Date(Status.now)
        const days = Math.round((new Date(d).setHours(0, 0, 0, 0) - a.setHours(0, 0, 0, 0)) / 86400000)
        return days === 0 ? "Hoy" : days === 1 ? "Mañana" : d.toLocaleDateString(Qt.locale("es_ES"), "ddd d MMM")
    }
    readonly property var unseen: pp.isOpen ? Notifs.list.values.filter(n => n && (n.summary || n.body)).slice(-3).reverse() : []

    // the newest pictures of the usual folders
    Item {
        visible: false
        Process {
            id: finder
            command: ["sh", "-c", "cd && find Pictures DCIM Downloads -maxdepth 4 -not -path '*/.*' -type f"
                + " \\( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' \\) -printf '%T@ %p\\n' 2>/dev/null | sort -rn | head -40 | cut -d' ' -f2-"]
            stdout: StdioCollector {
                onStreamFinished: pp.images = text.split("\n").filter(l => l).map(l => Quickshell.env("HOME") + "/" + l)
            }
        }
    }

    // ── The card ────────────────────────────────────────────────────────
    Item {
        id: top
        property real k: 1
        width: parent.width; height: 96
        opacity: Math.min(1, k)
        Rise { id: topRise; item: top }
        Connections { target: pp; function onEntering() { topRise.restart() } }
        ProfilePhoto { id: face; ink: Theme.qsRowInk; x: 2; anchors.verticalCenter: parent.verticalCenter; width: 88; height: 88
                       radius: Theme.r(88 * (0.5 - 0.16 * Math.min(1, top.k))); scale: 0.6 + 0.4 * top.k }
        Column {
            anchors { left: face.right; leftMargin: 16; right: pencil.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
            spacing: 5
            Label { width: parent.width; elide: Text.ElideRight
                    text: pp.editing ? "Editar perfil" : Profile.shownName; font.pixelSize: 23; color: Theme.qsRowInk }
            Label {
                width: parent.width; elide: Text.ElideRight
                visible: text !== ""
                font { pixelSize: 14; weight: Font.Normal }
                color: Profile.failed ? Theme.qsError : Theme.qsRowInkDim
                text: Profile.busy ? "Cambiando la foto…" : Profile.failed ? "No se pudo usar esa foto"
                    : pp.editing ? "Elige una foto o cambia tus datos"
                    : Profile.phone === "" ? "Sin número: añádelo con el lápiz"
                    : pp.showPhone ? Profile.phone : "Toca para ver el número"
                MouseArea { anchors { fill: parent; margins: -8 }
                            enabled: !pp.editing && Profile.phone !== ""; onClicked: pp.showPhone = !pp.showPhone }
            }
        }
        RoundKey { id: pencil; anchors { right: parent.right; rightMargin: 4; verticalCenter: parent.verticalCenter }
                   icon: pp.editing ? "arrow_back" : "edit"; onTapped: pp.editing ? pp.stopEditing() : pp.edit() }
    }

    // ── As it opens ─────────────────────────────────────────────────────
    TextKey {
        visible: !pp.editing
        icon: "qr_code_2"; order: 1
        text: pp.qrCode ? "Ocultar el código" : "Compartir mi contacto"
        onTapped: pp.qrCode = pp.qrCode ? null : QR.encode(Profile.vcard())
    }
    Rectangle {
        visible: !pp.editing && pp.qrCode !== null
        anchors.horizontalCenter: parent.horizontalCenter
        readonly property int n: pp.qrCode ? pp.qrCode.size : 1
        readonly property int cell: Math.floor(232 / (n + 4))
        width: cell * (n + 4); height: width
        radius: Theme.r(16)
        color: "#ffffff"
        Canvas {
            id: qrCanvas
            anchors.centerIn: parent
            width: parent.cell * parent.n; height: width
            readonly property var code: pp.qrCode
            onCodeChanged: requestPaint()
            onWidthChanged: requestPaint()
            onPaint: {
                const c = getContext("2d")
                c.reset()
                if (!code) return
                const s = width / code.size
                c.fillStyle = "#000000"
                for (let y = 0; y < code.size; y++)
                    for (let x = 0; x < code.size; x++) if (code.modules[y][x]) c.fillRect(x * s, y * s, s, s)
            }
        }
    }
    Head { visible: !pp.editing; text: "Lo próximo" }
    Label { visible: !pp.editing && pp.next.length === 0; x: 8; text: "Nada en el calendario"
            font { pixelSize: 14; weight: Font.Normal } color: Theme.qsRowInkDim }
    Repeater {
        model: pp.editing ? [] : pp.next
        delegate: Line {
            required property var modelData
            required property int index
            order: 2 + index
            badge: "event"; kind: "mint"
            lead: pp.dayOf(modelData.at) + " " + Qt.formatDateTime(new Date(modelData.at), "HH:mm")
            main: modelData.title || "Evento"
            icon: modelData.alarm >= 0 && !modelData.fired ? "alarm" : ""
        }
    }
    Head { visible: !pp.editing; text: "Avisos sin leer" + (Notifs.list.values.length > 3 ? " (" + Notifs.list.values.length + ")" : "") }
    Label { visible: !pp.editing && pp.unseen.length === 0; x: 8; text: "Ninguno"
            font { pixelSize: 14; weight: Font.Normal } color: Theme.qsRowInkDim }
    Repeater {
        model: pp.editing ? [] : pp.unseen
        delegate: Line {
            required property var modelData
            required property int index
            order: 5 + index
            badge: "chat_bubble"; kind: "white"
            lead: modelData ? modelData.appName : ""
            main: modelData ? modelData.summary || modelData.body : ""
            onTapped: { const n = modelData; pp.leave(); Notifs.open(n) }
        }
    }

    // ── The pencil ──────────────────────────────────────────────────────
    Field { id: nameField;  visible: pp.editing; hint: "Nombre"; icon: "person" }
    Field { id: phoneField; visible: pp.editing; hint: "Número de teléfono"; icon: "call"; input.inputMethodHints: Qt.ImhDialableCharactersOnly }
    GridView {
        visible: pp.editing && !pp.typing
        width: parent.width; height: cellHeight * (pp.images.length > 4 ? 2 : 1)
        cellWidth: Math.floor(width / 4); cellHeight: cellWidth
        clip: true
        model: pp.images
        delegate: Item {
            id: pic
            required property string modelData
            width: GridView.view.cellWidth; height: width
            Rectangle {
                anchors { fill: parent; margins: 4 }
                color: Theme.qsRow
                Image { anchors.fill: parent; source: "file://" + pic.modelData; asynchronous: true
                        sourceSize.width: 220; fillMode: Image.PreserveAspectCrop; clip: true }
                border { width: Theme.hue(1, Theme.line(0)); color: Theme.hue(Theme.hair, Theme.ink) }
                scale: choose.pressed ? 0.93 : 1
                Behavior on scale { NumberAnimation { duration: 120 } }
            }
            MouseArea { id: choose; anchors.fill: parent; onClicked: Profile.setPhoto(pic.modelData) }
        }
        Label { anchors.centerIn: parent; visible: pp.images.length === 0; text: "No hay fotos en Pictures, DCIM ni Downloads"
                font { pixelSize: 14; weight: Font.Normal } color: Theme.qsRowInkDim }
    }
    TextKey { visible: pp.editing; main: true; icon: "check"; text: "Guardar"; onTapped: pp.saveEdit() }

    // ── Pieces ──────────────────────────────────────────────────────────
    component Head: Label {
        x: 8
        topPadding: 4
        font.pixelSize: 13
        color: Theme.qsMintText
    }
    component Line: Rectangle {
        id: ln
        property string lead
        property string main
        property string icon
        property string badge
        property string kind: "dark"
        property int order: 0
        property real k: 1
        signal tapped()
        width: parent ? parent.width : 0; height: 60
        radius: Theme.r(22)
        color: lnTap.pressed ? Theme.qsRowPress : Theme.qsTile
        border { width: Theme.hue(1, Theme.line(0)); color: Theme.hue(Theme.hair, Theme.ink) }
        opacity: Math.min(1, k)
        Rise { id: lnRise; item: ln; order: ln.order }
        Connections { target: pp; function onEntering() { lnRise.restart() } }
        Badge { id: lnBadge; x: 10; anchors.verticalCenter: parent.verticalCenter; size: 40; icon: ln.badge; kind: ln.kind; k: ln.k; pressed: lnTap.pressed }
        Column {
            anchors { left: lnBadge.right; leftMargin: 12; right: parent.right; rightMargin: ln.icon ? 42 : 14; verticalCenter: parent.verticalCenter }
            spacing: 1
            Label { width: parent.width; elide: Text.ElideRight; maximumLineCount: 1; textFormat: Text.PlainText
                    text: ln.main.replace(/\n/g, " "); font.pixelSize: 15; color: Theme.qsRowInk }
            Label { width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText
                    text: ln.lead; font { pixelSize: 13; weight: Font.Normal } color: Theme.qsRowInkDim }
        }
        Icon { visible: ln.icon !== ""; anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
               text: ln.icon; font.pixelSize: 18; color: Theme.qsRowInkDim }
        MouseArea { id: lnTap; anchors.fill: parent; onClicked: ln.tapped() }
    }
    component RoundKey: Rectangle {
        id: rk
        property string icon
        signal tapped()
        width: 48; height: 48
        radius: Theme.r(rkTap.pressed ? 24 : 16)
        Behavior on radius { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
        color: rkTap.pressed ? Theme.qsRowPress : Theme.qsRow
        border { width: Theme.hue(1, Theme.line(0)); color: Theme.hue(Theme.hair, Theme.ink) }
        Icon { renderType: Text.NativeRendering; anchors.centerIn: parent; text: rk.icon; font { pixelSize: 27; variableAxes: ({ "FILL": Theme.hue(0, 1), "wght": Theme.hue(300, 700), "opsz": 24 }) } color: Theme.qsRowInk }
        MouseArea { id: rkTap; anchors.fill: parent; onClicked: rk.tapped() }
    }
    component TextKey: Rectangle {
        id: tk
        property string icon
        property string text
        property bool main: false
        property int order: 0
        property real k: 1
        opacity: Math.min(1, k)
        Rise { id: tkRise; item: tk; order: tk.order }
        Connections { target: pp; function onEntering() { tkRise.restart() } }
        signal tapped()
        readonly property color ink: main ? Theme.qsMintInk : Theme.qsRowInk
        width: parent ? parent.width : 0; height: 54
        radius: Theme.r(tkTap.pressed ? 18 : 27)
        Behavior on radius { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
        color: main ? Theme.qsMint : tkTap.pressed ? Theme.qsRowPress : Theme.qsRow
        border { width: Theme.hue(1, Theme.line(0)); color: Theme.hue(Theme.hair, Theme.ink) }
        Row {
            anchors.centerIn: parent
            spacing: 10
            Icon { renderType: Text.NativeRendering; anchors.verticalCenter: parent.verticalCenter; text: tk.icon; font { pixelSize: 26; variableAxes: ({ "FILL": Theme.hue(0, 1), "wght": Theme.hue(300, 700), "opsz": 24 }) } scale: 0.4 + 0.6 * tk.k; color: tk.ink }
            Label { anchors.verticalCenter: parent.verticalCenter; text: tk.text; font.pixelSize: 15; color: tk.ink }
        }
        MouseArea { id: tkTap; anchors.fill: parent; onClicked: tk.tapped() }
    }
    component Field: Rectangle {
        id: fd
        property string hint
        property string icon
        property alias input: ti
        width: parent ? parent.width : 0; height: 50
        radius: Theme.r(20)
        color: Theme.qsField
        border { width: Theme.line(1); color: Theme.edge(ti.activeFocus ? Theme.qsMint : Theme.qsHairline) }
        Icon { x: 16; anchors.verticalCenter: parent.verticalCenter; text: fd.icon; font.pixelSize: 20; color: Theme.qsRowInkDim }
        TextInput {
            id: ti
            anchors { fill: parent; leftMargin: 48; rightMargin: 16 }
            verticalAlignment: TextInput.AlignVCenter
            color: Theme.qsRowInk
            font { family: Theme.font; pixelSize: 16 }
            clip: true
            maximumLength: 60
            onAccepted: pp.stopTyping()
            Label { anchors.verticalCenter: parent.verticalCenter; visible: ti.text === ""; text: fd.hint
                    font { pixelSize: 16; weight: Font.Normal } color: Theme.qsRowInkDim }
        }
        // over the field, which would keep a short tap to itself
        MouseArea { anchors.fill: parent; onClicked: pp.startTyping(ti) }
    }
}
