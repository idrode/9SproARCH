// What fastfetch says of the phone (with the user's own config, its logo and
// colours left out), grown out of the bar of the quick settings' last row
// (GrowPanel.qml). Asked again each time the quick settings open (~0.1 s).
import Quickshell
import Quickshell.Io
import QtQuick

GrowPanel {
    id: fp
    spacing: 7

    property string title: ""       // user@host
    property var rows: []           // [{ k, v }]
    readonly property string os: {
        const r = rows.find(r => r.k === "OS")
        return r ? r.v.replace(/ (aarch64|x86_64)$/, "") : ""
    }
    function refresh() { proc.running = true }

    Item {
        width: parent.width; height: 30
        BarGlyph { id: logo; x: 6; anchors.verticalCenter: parent.verticalCenter
                   text: "\u{F303}"; font.pixelSize: 24; color: Theme.qsMintText }      // Arch
        Label { x: 42; anchors.verticalCenter: parent.verticalCenter
                text: fp.title; font.pixelSize: 17; color: Theme.qsRowInk }
        Process {
            id: proc
            // from the user's shell: fastfetch names the one it was started from
            command: [Quickshell.env("SHELL") || "sh", "-c", "fastfetch --logo none --pipe; true"]
            stdout: StdioCollector {
                onStreamFinished: {
                    const out = []
                    for (const l of text.replace(/\x1b\[[0-9;]*m/g, "").split("\n")) {
                        const m = l.match(/^\s*([^:]+): +(.+?)\s*$/)
                        if (!m) { if (/^\S+@\S+$/.test(l.trim())) fp.title = l.trim(); continue }
                        // the terminal would be this shell; the battery's own name says nothing
                        if (m[1] === "Terminal") continue
                        out.push({ k: m[1].replace(/^Battery.*/, "Battery").replace("Window Manager", "WM"), v: m[2] })
                    }
                    if (out.length) fp.rows = out
                }
            }
        }
    }
    Repeater {
        model: fp.rows
        delegate: Item {
            id: line
            required property var modelData
            width: parent ? parent.width : 0
            height: val.implicitHeight
            Label { x: 6; text: line.modelData.k; font.pixelSize: 14; color: Theme.qsMintText }
            Label {
                id: val
                x: 96; width: parent.width - x - 6
                text: line.modelData.v
                font { pixelSize: 14; weight: Font.Normal }
                color: Theme.qsRowInk
                wrapMode: Text.Wrap
            }
        }
    }
}
