// Teléfono: recent calls, keypad and contacts, and over them the call in
// progress. Data and orders: Tel (src/ui.rs), from the background service.
import QtQuick
import QtQuick.Window
import Telefono

Window {
    id: win
    width: 558; height: 1240
    visible: true
    color: Theme.bg
    title: "Teléfono"
    readonly property bool wide: width > height

    property var st: ({ calls: [] })
    property var calls: []
    property var people: []
    property bool answers: true         // the service does
    readonly property var live: st.calls || []
    property int tab: 0                 // 0 recent, 1 keypad, 2 contacts
    property bool callHidden: false     // the call goes on behind the lists
    readonly property int missed: calls.filter(c => !c.seen).length
    property real now: Date.now() / 1000
    Timer { interval: 500; repeat: true; running: win.live.length > 0; triggeredOnStart: true; onTriggered: win.now = Date.now() / 1000 }

    function read(what) {
        const all = what === "all"
        if (all || what === "state") {
            const s = Tel.get("state", "")
            answers = s !== ""
            st = Fmt.parse(s, { calls: [] })
        }
        if (all || what === "calls") calls = Fmt.parse(Tel.get("calls", ""), [])
        if (all) people = Fmt.parse(Tel.get("contacts", ""), [])
    }
    onLiveChanged: if (live.length === 0) callHidden = false
    // back in front: the address book may have changed, missed calls are seen
    onActiveChanged: if (active) { read("all"); see() }
    onTabChanged: see()
    function see() { if (active && tab === 0 && missed > 0) Tel.order("seen", "", "") }

    Connections {
        target: Tel
        function onChanged(what) { win.read(what); win.see() }
        function onFailed(text) { toast.show(text) }
        function onOpened(what) {
            win.callHidden = false
            if (what.startsWith("tel:")) { keypad.typed = decodeURIComponent(what.slice(4)); win.tab = 1 }
            else if (what === "--recientes") win.tab = 0
            else if (what.startsWith("--tab=")) win.tab = parseInt(what.slice(6))
        }
    }
    Component.onCompleted: { read("all"); Tel.start() }
    Shortcut {
        sequences: ["Back", "Esc"]
        onActivated: if (callScreen.visible) win.callHidden = true
                     else if (win.tab === 1 && keypad.typed !== "") keypad.typed = ""
                     else win.tab = 0
    }

    function dial(number) {
        if (!number) return
        if (!st.service) { toast.show(st.locked ? "La SIM está bloqueada" : "Sin servicio: no se puede llamar"); return }
        callHidden = false
        Tel.order("dial", number, "")
    }

    // ── the lists ──
    Item {
        id: content
        anchors { left: parent.left; right: parent.right; top: strip.bottom; bottom: nav.top }
        Recents { anchors.fill: parent; visible: win.tab === 0 }
        Keypad { id: keypad; anchors.fill: parent; visible: win.tab === 1 }
        People { anchors.fill: parent; visible: win.tab === 2 }
    }
    // the call behind, to go back to it
    Rectangle {
        id: strip
        width: parent.width; height: win.live.length && win.callHidden ? 56 : 0
        visible: height > 0
        color: Theme.accent
        Row {
            anchors.centerIn: parent; spacing: 10
            Sym { text: "call"; color: Theme.accentInk; filled: true; font.pixelSize: 20 }
            T { text: "Volver a la llamada"; color: Theme.accentInk; font.weight: Font.DemiBold }
        }
        MouseArea { anchors.fill: parent; onClicked: win.callHidden = false }
    }

    Rectangle {
        id: nav
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        height: win.wide ? 64 : 88
        color: Theme.bg
        Row {
            anchors.fill: parent
            Repeater {
                model: [{ i: "history", t: "Recientes" }, { i: "dialpad", t: "Teclado" }, { i: "person", t: "Contactos" }]
                Item {
                    id: cell
                    required property var modelData
                    required property int index
                    readonly property bool on: win.tab === index
                    width: nav.width / 3; height: nav.height
                    Rectangle {
                        id: pill
                        anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 8 }
                        width: 66; height: 34; radius: 17
                        color: cell.on ? Theme.accent : "transparent"
                        Behavior on color { ColorAnimation { duration: 160 } }
                        Sym { anchors.centerIn: parent; text: cell.modelData.i; filled: cell.on; color: cell.on ? Theme.accentInk : Theme.fgDim }
                        Rectangle {
                            visible: cell.index === 0 && win.missed > 0
                            x: 40; y: -2; width: Math.max(18, badge.implicitWidth + 10); height: 18; radius: 9
                            color: Theme.fg
                            T { id: badge; anchors.centerIn: parent; text: win.missed; color: "#000000"; font.pixelSize: 11; font.weight: Font.Bold }
                        }
                    }
                    T {
                        anchors { horizontalCenter: parent.horizontalCenter; top: pill.bottom; topMargin: 4 }
                        visible: !win.wide
                        text: cell.modelData.t; font.pixelSize: 12
                        color: cell.on ? Theme.fg : Theme.fgDim
                    }
                    MouseArea { anchors.fill: parent; onClicked: win.tab = cell.index }
                }
            }
        }
    }
    T {
        visible: !win.answers
        anchors { horizontalCenter: parent.horizontalCenter; bottom: nav.top; bottomMargin: 6 }
        text: "El servicio del teléfono no responde"; color: Theme.danger; font.pixelSize: 13
    }

    InCall { id: callScreen; anchors.fill: parent; visible: win.live.length > 0 && !win.callHidden }
    Toast { id: toast; room: nav.height + 20 }
}
