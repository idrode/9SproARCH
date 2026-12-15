// The Tailscale mark: nine dots, the T bright and the rest dim. While it
// connects, the dots play the app's own animation: the frames (a game of
// life) and the 300 ms step of TailscaleLogoView.kt in
// github.com/tailscale/tailscale-android (BSD-3-Clause, (c) Tailscale Inc &
// AUTHORS). It starts where the dots light up one by one into the T, and
// keeps looping until the connection is up.
import QtQuick

Grid {
    id: root
    property bool  connecting: false
    property color color: "#000000"
    property real  dot: 7               // dot size and gap: smaller in the bar
    property real  gap: 4

    readonly property string logo: "000111010"
    readonly property var frames: [
        "011101001", "011001010", "011000001", "001010000", "010000000",
        "000001000", "000000000", "001000000", "000000100", "000000110",
        "000100110", "000110010", "000110011", "000111001", "010111101"]
    readonly property int first: 8
    property int  frame: -1              // -1: the logo
    property bool passed: false          // one whole light-up already seen
    readonly property string dots: frame < 0 ? logo : frames[frame]

    function start() { if (frame < 0) { passed = false; frame = first } }
    onConnectingChanged: if (connecting) start()
    Component.onCompleted: if (connecting) start()

    Timer {
        interval: 300; repeat: true
        running: root.frame >= 0
        onTriggered: {
            if (root.frame === root.frames.length - 1) root.passed = true
            if (root.passed && !root.connecting) root.frame = -1
            else root.frame = (root.frame + 1) % root.frames.length
        }
    }

    columns: 3; spacing: root.gap
    Repeater {
        model: 9
        Rectangle {
            required property int index
            width: root.dot; height: root.dot; radius: Theme.r(root.dot / 2)
            color: root.color
            opacity: root.dots[index] === "1" ? 1 : 0.3
            Behavior on opacity { NumberAnimation { duration: 180 } }
        }
    }
}
