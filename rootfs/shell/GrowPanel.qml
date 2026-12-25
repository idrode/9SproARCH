// A small panel of the quick settings (QuickPanel.qml) that grows out of a
// button of the last row, upwards: PowerMenu.qml, FetchPanel.qml and
// ProfilePanel.qml. What it
// shows goes inside it, one thing under another. A tap outside closes it.
import QtQuick

Item {
    id: gp
    anchors.fill: parent

    property Item button: null      // what it grows out of
    property real boxWidth: 300
    property bool toLeft: false     // it keeps the button's right side, not the left one
    property real boxX: -1          // or its left side ends here
    property real lift: 0           // px up from the button's lower side
    Behavior on lift { enabled: gp.isOpen; NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
    property real fullHeight: body.implicitHeight + 28
    Behavior on fullHeight { enabled: gp.isOpen && !openAnim.running; NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
    property alias spacing: body.spacing
    default property alias content: body.data

    property real t: 0              // 0 the button, 1 the panel
    property bool isOpen: false
    readonly property bool shown: t > 0.001
    readonly property real e: Math.max(0, Math.min(1, t))

    function open()    { closeAnim.stop(); isOpen = true; openAnim.restart() }
    function close()   { openAnim.stop(); isOpen = false; closeAnim.restart() }
    function dismiss() { openAnim.stop(); closeAnim.stop(); isOpen = false; t = 0 }
    SpringAnimation { id: openAnim; target: gp; property: "t"; to: 1
                      spring: 3.6; damping: 0.36; mass: 1; epsilon: 0.002 }
    NumberAnimation { id: closeAnim; target: gp; property: "t"; to: 0
                      duration: 200; easing.type: Easing.OutCubic }

    visible: shown
    MouseArea { anchors.fill: parent; enabled: gp.shown; onClicked: gp.close() }
    Rectangle { anchors.fill: parent; color: "#000000"; opacity: 0.45 * gp.e }

    Rectangle {
        readonly property real bw: gp.button ? gp.button.width : 60
        readonly property real bh: gp.button ? gp.button.height : 60
        readonly property real bx: gp.button ? gp.button.parent.x + gp.button.x : 0
        readonly property real by: gp.button ? gp.button.parent.y + gp.button.y : 0
        // the spring's bounce goes up only, never past the screen's sides
        width: bw + (Math.min(gp.boxWidth, gp.width - 40) - bw) * gp.e
        height: bh + (gp.fullHeight - bh) * Math.max(0, gp.t)
        x: gp.boxX >= 0 ? bx + (gp.boxX - bx) * gp.e : gp.toLeft ? bx + bw - width : bx
        y: by + bh - height - gp.lift * gp.e
        radius: Theme.r(bh / 2 + (32 - bh / 2) * gp.e)
        color: Theme.qsPanel
        border { width: Theme.line(1); color: Theme.edge("#333333") }
        HardShadow { off: 6; opacity: gp.e }
        MouseArea { anchors.fill: parent }      // not a tap outside

        Item {
            anchors.fill: parent
            clip: true
            opacity: Math.max(0, (gp.e - 0.35) / 0.65)
            Column {
                id: body
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 14 }
                spacing: 8
            }
        }
    }
}
