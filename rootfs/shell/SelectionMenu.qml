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
// It goes away after an action, after a few seconds, or when the focused
// window changes. The layer is just the pill (mapped only while shown):
// taps elsewhere go on to the app as always.
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import QtQuick

PanelWindow {
    id: root

    property bool shown: false
    readonly property real sw: screen ? screen.width : 558
    readonly property real sh: screen ? screen.height : 1240
    property real px: sw / 2          // where the selection was touched
    property real py: sh / 2
    readonly property string appId: ToplevelManager.activeToplevel ? ToplevelManager.activeToplevel.appId : ""
    readonly property bool terminal: ["kitty", "foot", "Alacritty", "org.wezfurlong.wezterm"].includes(appId)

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
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    function hide() { shown = false; hideTimer.stop() }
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
                if (!root.armed) return
                if (line === "sel") settle.restart()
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
                root.shown = true
                hideTimer.restart()
            }
        }
    }
    Timer { id: hideTimer; interval: 5000; onTriggered: root.hide() }

    // ── Actions ─────────────────────────────────────────────────────────
    function key(mods, k) {
        Hyprland.dispatch('hl.dsp.send_shortcut({ mods = "' + mods + '", key = "' + k + '" })')
    }
    function act(what) {
        hide()
        if (what === "copy")
            Quickshell.execDetached(["sh", "-c", "wl-paste --primary --no-newline | wl-copy"])
        else if (what === "cut") key("CTRL", "X")
        else if (what === "paste") key(terminal ? "CTRL SHIFT" : "CTRL", "V")
        else if (what === "all") key("CTRL", "A")
    }

    // ── The pill ────────────────────────────────────────────────────────
    Rectangle {
        id: pill
        width: row.implicitWidth + 12
        height: 44
        radius: 22
        color: Theme.island
        border.color: Theme.islandEdge
        border.width: 1

        Row {
            id: row
            anchors.centerIn: parent
            Repeater {
                model: [
                    { key: "cut",   label: "Cortar",           term: false },
                    { key: "copy",  label: "Copiar",           term: true  },
                    { key: "paste", label: "Pegar",            term: true  },
                    { key: "all",   label: "Seleccionar todo", term: false },
                ].filter(b => b.term || !root.terminal)
                delegate: Rectangle {
                    required property var modelData
                    width: lbl.implicitWidth + 24
                    height: 36
                    radius: 18
                    color: tap.pressed ? Theme.tile : "transparent"
                    Label {
                        id: lbl
                        anchors.centerIn: parent
                        text: modelData.label
                        font.pixelSize: 13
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
