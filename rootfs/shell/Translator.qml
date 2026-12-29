pragma Singleton
// The screen, translated in its place: from the quick settings' "Traductor"
// button. grim takes the picture, the app (~/.local/bin/traductor, offline)
// reads it, translates it and draws it again; ScreenTranslate.qml shows it.
// A long press on the button opens the app itself.
// qs ipc call translate screen|app|close|state
import Quickshell
import Quickshell.Io
import QtQuick

Singleton {
    id: root

    readonly property string app: Quickshell.env("HOME") + "/.local/bin/traductor"
    readonly property string dir: Quickshell.env("XDG_RUNTIME_DIR") + "/nx769j-translate"
    // "": nothing; "wait": the panel is closing; "shot"; "work"; "done"
    property string stage: ""
    readonly property bool active: stage === "work" || stage === "done"
    property int turn: 0                 // a new file name each time: Image keeps the old ones
    property string before: ""           // the pictures
    property string after: ""
    property var answer: ({})            // the app's JSON

    function screen() {
        if (stage !== "" && stage !== "done") return
        clear()
        stage = "wait"
        panelGone.restart()
    }
    function openApp(text) { clear(); Quickshell.execDetached(text ? [app, text] : [app]) }
    function clear() {
        panelGone.stop()
        shot.running = false
        work.running = false
        stage = ""; before = ""; after = ""; answer = ({})
        // what was on the screen does not stay around
        Quickshell.execDetached(["rm", "-rf", dir])
    }

    Timer {
        id: panelGone
        interval: 550
        onTriggered: {
            root.turn++
            root.stage = "shot"
            shot.command = ["sh", "-c", 'mkdir -p -m 700 "$1" && exec grim -l 1 "$2"', "sh", root.dir, root.dir + "/in" + root.turn + ".png"]
            shot.running = true
        }
    }
    Process {
        id: shot
        onExited: code => {
            if (root.stage !== "shot") return
            if (code !== 0) { root.stage = "work"; root.end({ error: "No se ha podido capturar la pantalla" }); return }
            const file = root.dir + "/in" + root.turn + ".png", out = root.dir + "/out" + root.turn + ".png"
            root.before = "file://" + file
            root.stage = "work"
            work.command = [root.app, "--screen", file, out]
            work.running = true
        }
    }
    Process {
        id: work
        stdout: StdioCollector { id: said }
        onExited: {
            if (root.stage !== "work") return
            let r
            // the engine's libraries talk too: the answer is the last line
            try { r = JSON.parse(said.text.trim().split("\n").pop()) } catch (e) { r = { error: "El traductor no ha respondido" } }
            root.end(r)
        }
    }
    function end(r) {
        if (r.text !== undefined) after = "file://" + dir + "/out" + turn + ".png"
        answer = r
        stage = "done"
    }

    IpcHandler {
        target: "translate"
        function screen() { root.screen() }
        function app() { root.openApp("") }
        function close() { root.clear() }
        function state(): string { return root.stage + " " + JSON.stringify(root.answer) }
    }
}
