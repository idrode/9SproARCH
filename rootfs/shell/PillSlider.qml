// Slider of the quick settings (brightness), in the style of the laptop
// island's M3 "expressive" slider: the Touch Bar's moon, whose phase follows
// the value, then a thick track split by a vertical pill handle (thinner
// while dragging) and a stop dot at the end of the inactive part. Sized for a
// finger. Reports values 0..1 while dragging (moved).
import QtQuick

Item {
    id: s
    property real value: 0.5
    property color fill: Theme.qsAccent
    property real stretch: 0
    signal moved(real v)

    implicitHeight: 56 + stretch

    // the track follows the finger without delay, other changes animate
    property bool dragging: drag.pressed
    property real dragFrac: 0
    property real frac: dragging ? dragFrac : Math.max(0, Math.min(1, value))
    Behavior on frac {
        enabled: !s.dragging
        NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
    }

    MoonIcon {
        id: ico
        anchors { left: parent.left; leftMargin: 4; verticalCenter: parent.verticalCenter }
        size: 32
        color: Theme.fg
        level: s.frac
    }

    Item {
        id: track
        anchors { left: ico.right; leftMargin: 14; right: parent.right; rightMargin: 6
                  top: parent.top; bottom: parent.bottom }
        readonly property real handleW: drag.pressed ? 4 : 6
        readonly property real gap: 5
        readonly property real usable: width - handleW
        readonly property real hx: s.frac * usable
        readonly property real th: 32 + s.stretch / 3      // track thickness

        Rectangle {     // active part
            anchors.verticalCenter: parent.verticalCenter
            width: Math.max(0, track.hx - track.gap)
            height: track.th; radius: Theme.r(track.th / 2)
            visible: width > 1
            border { width: Theme.line(0); color: Theme.ink }
            color: s.fill
        }
        Rectangle {     // inactive part
            anchors.verticalCenter: parent.verticalCenter
            x: track.hx + track.handleW + track.gap
            width: Math.max(0, track.width - x)
            height: track.th; radius: Theme.r(track.th / 2)
            visible: width > 1
            border { width: Theme.line(0); color: Theme.ink }
            color: Theme.qsTrack
            Rectangle {     // stop dot at its end
                anchors { right: parent.right; rightMargin: 13; verticalCenter: parent.verticalCenter }
                width: 6; height: 6; radius: Theme.r(3)
                color: Theme.edge(s.fill)
                visible: parent.width > 32
            }
        }
        Rectangle {     // handle
            anchors.verticalCenter: parent.verticalCenter
            x: track.hx
            width: track.handleW
            height: 50 + s.stretch / 2
            radius: Theme.r(width / 2)
            color: Theme.edge(s.fill)
            Behavior on width { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
        }
    }

    MouseArea {
        id: drag
        // the whole row is the touch area, mapped onto the track
        anchors.fill: parent
        preventStealing: true
        function set(mx) {
            const p = mapToItem(track, mx, 0).x
            const v = Math.max(0, Math.min(1, (p - track.handleW / 2) / track.usable))
            s.dragFrac = v
            s.moved(v)
        }
        onPressed: mouse => set(mouse.x)
        onPositionChanged: mouse => { if (pressed) set(mouse.x) }
    }
}
