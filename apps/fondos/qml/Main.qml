// Fondos: the wallpapers of the home and lock screens, still (in layers) or moving. Pages: the pictures, the
// framing, the layers. The work is Editor's (Rust, src/editor.rs).
import QtQuick
import QtQuick.Window
import QtQuick.Controls.Basic
import Fondos

Window {
    id: win
    width: 558; height: 1240
    visible: true
    color: Theme.bg
    title: "Fondos"

    function frame(url) { stack.push(framePage, { source: url }) }
    function edit(url, x, y, w, h) {
        Editor.open(url.toString(), x || 0, y || 0, w || 0, h || 0)
        stack.push(editPage, { dirty: (w || 0) > 0, source: url })
    }
    readonly property var placeNames: ({ home: "en el escritorio", lock: "en el bloqueo", both: "en los dos" })
    function saved(text) { pick.saved++; pick.go(0); stack.pop(null); toast(text) }
    function toast(t) { toastText.text = t; toastBox.opacity = 1; toastTimer.restart() }
    // the island changes them too
    onActiveChanged: if (active) Editor.look()
    Connections { target: Editor; function onErrorChanged() { if (Editor.error !== "") win.toast(Editor.error) } }

    StackView {
        id: stack
        anchors.fill: parent
        focus: true
        initialItem: PickPage { id: pick }
        pushEnter: Transition { NumberAnimation { property: "x"; from: stack.width; to: 0; duration: 260; easing.type: Easing.OutCubic } }
        pushExit: Transition { NumberAnimation { property: "x"; from: 0; to: -stack.width * 0.25; duration: 260; easing.type: Easing.OutCubic } }
        popEnter: Transition { NumberAnimation { property: "x"; from: -stack.width * 0.25; to: 0; duration: 260; easing.type: Easing.OutCubic } }
        popExit: Transition { NumberAnimation { property: "x"; from: 0; to: stack.width; duration: 260; easing.type: Easing.OutCubic } }
    }
    // the shell's back gesture sends XF86Back
    Shortcut {
        sequences: ["Back", "Esc"]
        onActivated: { const p = stack.currentItem; if (stack.depth === 1) p.up(); else if (p.back) p.back(); else stack.pop() }
    }
    Component { id: framePage; FramePage {} }
    Component { id: editPage; EditPage {} }

    // for tests without a finger: --test-frame=URL, --test-edit=URL, --test-tool=NAME, --test-shot=FILE (after 12 s,
    // or --test-wait=MS before it, and quits), --test-do=JS (3 s before that, with `p` the page)
    Component.onCompleted: { Editor.look(); for (const a of Qt.application.arguments) {
        if (a.startsWith("--test-frame=")) frame(a.slice(13))
        else if (a.startsWith("--test-edit=")) edit(a.slice(12))
        else if (a.startsWith("--test-tool=")) stack.currentItem.tool = a.slice(12)
        else if (a === "--test-touch") touch.start()       // a tap, a stroke with the eraser, then saves and puts it
        else if (a.startsWith("--test-wait=")) shot.interval = parseInt(a.slice(12))
        else if (a.startsWith("--test-do=")) { todo.code = a.slice(10); todo.interval = Math.max(500, shot.interval - 3000); todo.start() }
        else if (a.startsWith("--test-shot=")) { shot.file = a.slice(12); shot.start() }
    } }
    Timer { id: touch; interval: 9000; onTriggered: {
        const p = stack.currentItem
        p.testFinger([[60, 60]])
        p.tool = "erase"; p.testFinger([[100, 1000], [450, 1000]])
        console.log("layers", Editor.layers, "clock", Editor.clock_top)
        p.tool = "layers"
        Editor.save("both", "")
    } }
    Timer { id: todo; property string code; onTriggered: new Function("p", "win", "Editor", code)(stack.currentItem, win, Editor) }
    Timer { id: shot; property string file; interval: 12000; onTriggered: win.contentItem.grabToImage(r => { r.saveToFile(file); Qt.quit() }) }

    Rectangle {
        id: toastBox
        anchors { bottom: parent.bottom; bottomMargin: 200; horizontalCenter: parent.horizontalCenter }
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
