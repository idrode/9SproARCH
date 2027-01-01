// A small panel of the quick settings (QuickPanel.qml) that grows out of a
// button of the last row, upwards: PowerMenu.qml, FetchPanel.qml and
// ProfilePanel.qml. What it
// shows goes inside it, one thing under another. A tap outside closes it.
import QtQuick

Item {
    id: gp
    readonly property Item boxItem: box
    readonly property rect goal: {      // where it ends up (the square one)
        const b = button, w = boxWidth
        if (!b) return Qt.rect(0, 0, 0, 0)
        const bx = b.parent.x + b.x, by = b.parent.y + b.y
        const gx = boxX >= 0 ? boxX : toLeft ? bx + b.width - w : bx
        return Qt.rect(gx, level ? by + b.height - fullHeight : by + b.height - Math.max(b.height + 12, lift) - fullHeight, w, fullHeight)
    }
    anchors.fill: parent

    property Item button: null      // what it grows out of
    property real boxWidth: 300
    property bool toLeft: false     // it keeps the button's right side, not the left one
    property bool level: false      // it stays level with the button's lower side, beside it
    property real boxX: -1          // or its left side ends here
    property real lift: 0           // px up from the button's lower side
    Behavior on lift { enabled: gp.isOpen; NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
    property real fullHeight: body.implicitHeight + 28
    Behavior on fullHeight { enabled: gp.isOpen && !openAnim.running && !openEase.running; NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
    // the "tarjeta" theme: square corners, and it ends up just above its button
    property bool square: false
    property var pass: null      // (x, y) of a tap outside: true if it took it
    readonly property real boxMid: box.x + box.width / 2
    readonly property real boxY: box.y
    property alias spacing: body.spacing
    default property alias content: body.data

    // 0 the button, 1 the panel. In the "tarjeta" theme it runs at a steady pace
    // while opening and each measure takes its own curve from it (below), so
    // none of them stops short while another is still moving
    property real t: 0
    property bool opening: false
    readonly property real wk: !square || !opening ? Math.max(0, Math.min(1, t))
                               : 1 - Math.pow(1 - Math.max(0, Math.min(1, t)), 3)         // width, sides
    readonly property real hk: !square || !opening ? Math.max(0, t)
                               : 1 + 1.9 * Math.pow(t - 1, 3) + 0.9 * Math.pow(t - 1, 2)  // height: a soft bounce
    property bool isOpen: false
    signal entering()               // opening: what is inside comes in one by one (Rise.qml)
    readonly property bool shown: t > 0.001
    readonly property real e: wk

    function open() {
        closeAnim.stop()
        if (square) { t = 1 - Math.cbrt(1 - e); opening = true }     // from where it looks now
        isOpen = true
        entering()
        ;(square ? openEase : openAnim).restart()
    }
    function close() {
        openAnim.stop(); openEase.stop()
        if (square) { const now = e; opening = false; t = now }
        isOpen = false
        closeAnim.restart()
    }
    function dismiss() { openAnim.stop(); openEase.stop(); closeAnim.stop(); isOpen = false; opening = false; t = 0 }
    NumberAnimation { id: openEase; target: gp; property: "t"; to: 1
                      duration: 400; easing.type: Easing.Linear }
    SpringAnimation { id: openAnim; target: gp; property: "t"; to: 1
                      spring: 3.6; damping: 0.36; mass: 1; epsilon: 0.002 }
    NumberAnimation { id: closeAnim; target: gp; property: "t"; to: 0
                      duration: gp.square ? 280 : 200; easing.type: Easing.OutCubic }

    visible: shown
    MouseArea { anchors.fill: parent; enabled: gp.square ? gp.isOpen : gp.shown
                onClicked: m => { if (!(gp.pass && gp.pass(m.x, m.y))) gp.close() } }
    Rectangle { anchors.fill: parent; color: "#000000"; opacity: gp.square ? 0 : 0.45 * gp.e }

    Rectangle {
        id: box
        GlassEdge { visible: Theme.glass && !Theme.mango && gp.square }
        readonly property real bw: gp.button ? gp.button.width : 60
        readonly property real bh: gp.button ? gp.button.height : 60
        readonly property real bx: gp.button ? gp.button.parent.x + gp.button.x : 0
        readonly property real by: gp.button ? gp.button.parent.y + gp.button.y : 0
        // the spring's bounce goes up only, never past the screen's sides
        width: bw + ((gp.square ? gp.boxWidth : Math.min(gp.boxWidth, gp.width - 40)) - bw) * gp.e
        height: bh + (gp.fullHeight - bh) * gp.hk
        x: gp.boxX >= 0 ? bx + (gp.boxX - bx) * gp.e : gp.toLeft ? bx + bw - width : bx
        y: gp.level ? by + bh - height : by + bh - height - (gp.square ? Math.max(bh + 12, gp.lift) : gp.lift) * gp.e
        opacity: gp.square ? Math.min(1, gp.e * 4) : 1      // fades in over its button
        radius: gp.square ? Theme.r(18 + 12 * gp.e) : Theme.r(bh / 2 + (32 - bh / 2) * gp.e)
        color: gp.square ? Theme.hue(Theme.slabTop, Theme.pick("#f2000000", Theme.white)) : Theme.qsPanel
        border { width: Theme.line(1); color: gp.square ? Theme.hue(Theme.hair, Theme.edge("transparent")) : Theme.edge("#333333") }
        HardShadow { off: 6; opacity: gp.e }
        MouseArea { anchors.fill: parent }      // not a tap outside

        Item {
            anchors.fill: parent
            clip: true
            opacity: gp.square ? Math.max(0, (gp.e - 0.5) / 0.5) : Math.max(0, (gp.e - 0.35) / 0.65)
            Column {
                id: body
                // square: already as wide as it will be and still on the screen, the
                // box only uncovers it; nothing is laid out again while it grows
                width: (gp.square ? gp.boxWidth : box.width) - 28
                x: gp.square ? gp.goal.x + 14 - box.x : 14
                anchors { bottom: parent.bottom; bottomMargin: 14 }
                spacing: 8
            }
        }
    }
}
