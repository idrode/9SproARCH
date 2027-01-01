// A pill of the status bar, in the colour of Theme.barPill: as wide as what it
// holds, and it stretches to the right when an icon comes or goes. With `atRight`
// what it holds goes with its right end (new icons come in on the left).
import QtQuick

Item {
    id: pill
    property bool atRight: false
    default property alias content: row.data
    readonly property real goal: row.implicitWidth + 2 * Theme.barPillPad     // once it has stretched

    width: goal
    height: Theme.islandDot
    // not while the bar is being put together
    property bool ready: false
    Timer { interval: 600; running: true; onTriggered: pill.ready = true }
    Behavior on width { enabled: pill.ready; NumberAnimation { duration: 320; easing.type: Easing.OutCubic } }

    Rectangle {
        anchors.fill: parent
        radius: Theme.r(height / 2)
        color: Theme.barPill
        border { width: Theme.name === "negro" ? 1 : Theme.line(0); color: Theme.name === "negro" ? Theme.hair : Theme.ink }
    }
    Item {      // an icon that comes is uncovered by the end that moves
        anchors.fill: parent
        clip: true
        Row {
            id: row
            spacing: 6
            x: pill.atRight ? pill.width - Theme.barPillPad - width : Theme.barPillPad
            height: parent.height
        }
    }
}
