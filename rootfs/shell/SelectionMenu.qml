// Text selection menu: select text in any app (kitty, Firefox, Chromium...)
// and a small pill shows up next to where you touched, with Cortar /
// Copiar / Pegar / Seleccionar todo.
//
// How it knows: an app with text selected offers it as the "primary
// selection"; `wl-paste --primary --watch` (wl-clipboard, over the
// data-control protocol) tells us each time it changes. While the finger
// is still dragging the selection keeps changing, so the pill waits until
// it has been still for a moment. Where: the last finger position, from
// `hyprctl touchpos` (PhoneTouch.cpp in the Hyprland plugin; the finger does
// not move the cursor), clamped to the screen.
//
// The actions:
//   Copiar ........... primary selection -> clipboard (wl-paste | wl-copy),
//                      works with any app
//   Cortar, Pegar,
//   Seleccionar todo . Ctrl+X / Ctrl+V / Ctrl+A sent to the focused window
//                      (kitty: Ctrl+Shift+V to paste; no cut / select all
//                      in a terminal)
// Termux style (with the Hyprland plugin, PhoneTouch.cpp, which posts
// socket2 events phonetouch>>...):
//   - it stays until you choose or touch somewhere else (phonetouch>>down;
//     touches on the pill itself are not reported), or the window changes;
//   - a long press (phonetouch>>hold) that selects nothing brings a "Pegar"
//     bubble (with "Seleccionar todo" outside terminals) only in a terminal
//     or with a text field in use (`hyprctl textfield`), if the clipboard has
//     something; never on the home screen, whose long press is its own menu;
//   - kitty: a long press selects the word and SelectionHandles.qml draws
//     handles at its ends; after Copiar / Pegar `hyprctl kselclear` drops the
//     selection in kitty and the handles.
// Firefox and Chromium for Linux have their own touch menu (and handles):
// there it stays out of the way.
// Android apps (Droidloom), Firefox among them: Android 17 leaves its floating
// Copy / Paste menu to a SystemUI service that Droidloom does not have, so a
// long press on a text field showed handles and no menu. Ours comes up there,
// only if a text field is in use (`hyprctl textfield`, from the plugin): on
// links, images or the address bar without focus the app shows its own.
// Android does not set the primary selection, so Copiar is Ctrl+C.
// The layer is just the pill (mapped only while shown): taps elsewhere go on
// to the app as always.
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import QtQuick

PanelWindow {
    id: root

    property bool shown: false
    property bool pasteOnly: false     // long press with nothing selected
    readonly property real sw: screen ? screen.width : 558
    readonly property real sh: screen ? screen.height : 1240
    property real px: sw / 2          // where the selection was touched
    property real py: sh / 2
    readonly property string appId: ToplevelManager.activeToplevel ? ToplevelManager.activeToplevel.appId : ""
    readonly property bool terminal: ["kitty", "foot", "Alacritty", "org.wezfurlong.wezterm"].includes(appId)
    // apps with their own touch selection menu: ours would be a second one
    readonly property bool ownMenu: ["firefox", "chromium", "google-chrome"].includes(appId)
    readonly property bool android: appId === "org.mozilla.firefox" || appId.startsWith("com.android.")

    // above the finger (under it if there is no room), inside the screen
    anchors { top: true; left: true }
    margins.left: Math.max(8, Math.min(sw - pill.width - 8, px - pill.width / 2))
    margins.top: py - pill.height - 28 < Theme.barHeight + 4 ? py + 28 : py - pill.height - 28
    implicitWidth: pill.width
    implicitHeight: pill.height
    visible: shown
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "nx769j-selection-menu"
    TouchLog { name: "nx769j-selection-menu" }   // press log (TouchLog.qml)
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    function hide() { shown = false; pasteTimer.stop() }
    onAppIdChanged: hide()

    // ── Watching the selection ──────────────────────────────────────────
    property bool armed: false          // ignore the selection there was at start
    Timer { running: true; interval: 1500; onTriggered: root.armed = true }
    Process {
        id: watcher
        running: true
        command: ["wl-paste", "--primary", "--watch", "sh", "-c",
                  "[ \"$CLIPBOARD_STATE\" = data ] && echo sel || echo clear"]
        stdout: SplitParser {
            onRead: line => {
                if (!root.armed || root.ownMenu || root.android) return
                if (line === "sel") { pasteTimer.stop(); settle.restart() }
                else { settle.stop(); root.hide() }
            }
        }
        // wl-paste exits if the compositor restarts its data-control: again
        onRunningChanged: if (!running) restartLater.start()
    }
    Timer { id: restartLater; interval: 2000; onTriggered: watcher.running = true }
    // the selection stopped changing: ask where the finger was, then show
    Timer { id: settle; interval: 450; onTriggered: cursor.running = true }
    Process {
        id: cursor
        command: ["hyprctl", "touchpos"]
        stdout: StdioCollector {
            onStreamFinished: {
                const m = text.match(/(-?[\d.]+),\s*(-?[\d.]+)/)
                if (m) { root.px = +m[1]; root.py = +m[2] }
                root.pasteOnly = false
                root.shown = true
            }
        }
    }

    // ── Touches from the plugin ─────────────────────────────────────────
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name !== "phonetouch")
                return
            const d = event.data.split(",")
            if (d[0] === "down" || d[0] === "hgrab") {
                settle.stop()
                root.hide()
            } else if (d[0] === "hold" && !root.ownMenu && root.appId !== "") {
                // if the app selects something the watcher shows the full pill;
                // if nothing changes, it was a long press to paste
                root.hide()
                root.px = +d[1]; root.py = +d[2]
                // kitty: its selection only lands in the primary when the
                // finger lifts (ksel), so wait for that there
                if (!root.terminal) pasteTimer.restart()
            } else if (d[0] === "ksel") {
                pasteTimer.restart()
            }
        }
    }
    Timer { id: pasteTimer; interval: 700; onTriggered: (root.terminal ? clipCheck : fieldCheck).running = true }
    Process {
        id: fieldCheck
        command: ["hyprctl", "textfield"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (!text.startsWith("active") || root.appId === "") return
                if (!root.android) { clipCheck.running = true; return }
                root.pasteOnly = false
                root.shown = true
            }
        }
    }
    Process {
        id: clipCheck
        command: ["wl-paste", "--list-types"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (text.trim() === "") return       // empty clipboard: nothing to paste
                root.pasteOnly = true
                root.shown = true
            }
        }
    }

    // ── Actions ─────────────────────────────────────────────────────────
    function key(mods, k) {
        if (android) {
            // Droidloom looks at the Ctrl key itself, not at the modifiers
            // that send_shortcut sets: press it
            const st = (m, kk, s) => Hyprland.dispatch('hl.dsp.send_key_state({ mods = "' + m + '", key = "' + kk
                + '", state = "' + s + '", window = "activewindow" })')
            st("", "Control_L", "down")
            st(mods, k, "down")
            st(mods, k, "up")
            st("", "Control_L", "up")
            return
        }
        Hyprland.dispatch('hl.dsp.send_shortcut({ mods = "' + mods + '", key = "' + k + '" })')
    }
    function act(what) {
        hide()
        if (what === "copy" && android) key("CTRL", "C")
        else if (what === "copy")
            // then drop kitty's touch selection and its handles (Termux does too)
            Quickshell.execDetached(["sh", "-c", "wl-paste --primary --no-newline | wl-copy; hyprctl kselclear >/dev/null"])
        else if (what === "cut") key("CTRL", "X")
        else if (what === "paste") {
            if (terminal) Quickshell.execDetached(["hyprctl", "kselclear"])
            key(terminal ? "CTRL SHIFT" : "CTRL", "V")
        }
        else if (what === "all") key("CTRL", "A")
    }

    // ── The pill ────────────────────────────────────────────────────────
    Rectangle {
        id: pill
        // a grey pill, like the one of GrapheneOS
        width: row.implicitWidth + 12
        height: 58
        radius: Theme.r(height / 2)
        color: Theme.pick("#3a3a3d", "#ffffff")
        border.color: Theme.islandEdge
        border.width: Theme.neo ? 3 : 0
        // it grows a little as it comes up
        opacity: root.shown ? 1 : 0
        scale: root.shown ? 1 : 0.88
        Behavior on opacity { enabled: root.shown; NumberAnimation { duration: 120 } }
        Behavior on scale { enabled: root.shown; NumberAnimation { duration: 190; easing.type: Easing.OutCubic } }

        Row {
            id: row
            anchors.centerIn: parent
            Repeater {
                model: [
                    { key: "cut",   label: "Cortar",           term: false, paste: false },
                    { key: "copy",  label: "Copiar",           term: true,  paste: false },
                    { key: "paste", label: "Pegar",            term: true,  paste: true  },
                    { key: "all",   label: "Seleccionar todo", term: false, paste: true  },
                ].filter(b => (b.term || !root.terminal) && (b.paste || !root.pasteOnly))
                delegate: Rectangle {
                    required property var modelData
                    width: lbl.implicitWidth + 34
                    height: 46
                    radius: Theme.r(height / 2)
                    color: tap.pressed ? Theme.pick("#5c5c61", Theme.mint) : "transparent"
                    Label {
                        id: lbl
                        anchors.centerIn: parent
                        text: modelData.label
                        font.pixelSize: 17
                    }
                    TapHandler {
                        id: tap
                        onTapped: root.act(modelData.key)
                    }
                }
            }
        }
    }
}
