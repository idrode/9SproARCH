// Mensajes: SMS. The list of conversations, one of them, a new one.
import QtQuick
import QtQuick.Window
import QtQuick.Controls.Basic
import Telefono

Window {
    id: win
    width: 558; height: 1240
    visible: true
    color: Theme.bg
    title: "Mensajes"

    property var threads: []
    property var people: []
    property var st: ({})
    property int revision: 0            // the messages changed
    property var drafts: ({})           // what is being written, by conversation

    function read(what) {
        const all = what === "all"
        if (all || what === "messages") { threads = Fmt.parse(Tel.get("threads", ""), []); revision++ }
        if (all || what === "state") st = Fmt.parse(Tel.get("state", ""), {})
        if (all) people = Fmt.parse(Tel.get("contacts", ""), [])
    }
    onActiveChanged: if (active) read("all")
    Connections {
        target: Tel
        function onChanged(what) { win.read(what) }
        function onFailed(text) { toast.show(text) }
        function onOpened(what) {
            // sms:NUMBER?body=TEXT; numbers and senders with letters
            const m = what.match(/^sms:(?:\/\/)?([^?]*)(?:\?(?:.*&)?body=([^&]*))?/)
            if (m && m[1]) win.openChat(decodeURIComponent(m[1]), m[2] ? decodeURIComponent(m[2]) : "")
            else if (what === "--nuevo") win.write()
        }
    }
    Component.onCompleted: { read("all"); Tel.start() }

    function nameOf(number) {
        const k = Tel.key(number)
        for (const p of people) for (const n of p.phones) if (Tel.key(n.number) === k) return p
        return null
    }
    function openChat(number, text) {
        const k = Tel.key(number)
        if (text) drafts[k] = text
        if (stack.depth > 1) stack.pop(null, StackView.Immediate)
        stack.push(chat, { number: number, key: k })
    }
    function write() { stack.push(fresh) }

    StackView {
        id: stack
        anchors.fill: parent
        focus: true
        initialItem: Threads {}
        pushEnter: Transition { NumberAnimation { property: "x"; from: stack.width; to: 0; duration: 260; easing.type: Easing.OutCubic } }
        pushExit: Transition { NumberAnimation { property: "x"; from: 0; to: -stack.width * 0.25; duration: 260; easing.type: Easing.OutCubic } }
        popEnter: Transition { NumberAnimation { property: "x"; from: -stack.width * 0.25; to: 0; duration: 260; easing.type: Easing.OutCubic } }
        popExit: Transition { NumberAnimation { property: "x"; from: 0; to: stack.width; duration: 260; easing.type: Easing.OutCubic } }
    }
    Shortcut { sequences: ["Back", "Esc"]; onActivated: if (stack.depth > 1) stack.pop() }
    Component { id: chat; Chat {} }
    Component { id: fresh; NewMessage {} }
    Toast { id: toast; room: 110 }
}
