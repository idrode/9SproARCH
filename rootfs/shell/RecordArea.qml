// Choosing what to record (Recorder.qml): the screen dims and a finger draws
// the area; lifting it starts the recording. A tap takes the whole screen.
// Near an edge of the screen the area snaps to it.
import Quickshell
import Quickshell.Wayland
import QtQuick

PanelWindow {
    id: win
    visible: Recorder.choosing
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "nx769j-record"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    onVisibleChanged: drawn = false

    readonly property int snap: 14
    readonly property int least: 60     // smaller than this is a tap
    property bool drawn: false
    property point a
    property point b
    function near(v, max) { return v < snap ? 0 : v > max - snap ? max : v }
    readonly property real x0: near(Math.min(a.x, b.x), width)
    readonly property real y0: near(Math.min(a.y, b.y), height)
    readonly property real x1: near(Math.max(a.x, b.x), width)
    readonly property real y1: near(Math.max(a.y, b.y), height)
    readonly property bool enough: drawn && x1 - x0 >= least && y1 - y0 >= least

    component Dim: Rectangle { color: "#99000000" }
    Dim { width: parent.width; height: win.drawn ? win.y0 : parent.height }
    Dim { visible: win.drawn; y: win.y1; width: parent.width; height: parent.height - y }
    Dim { visible: win.drawn; y: win.y0; width: win.x0; height: win.y1 - win.y0 }
    Dim { visible: win.drawn; x: win.x1; y: win.y0; width: parent.width - x; height: win.y1 - win.y0 }

    Rectangle {
        visible: win.drawn
        x: win.x0; y: win.y0
        width: win.x1 - win.x0; height: win.y1 - win.y0
        color: "transparent"
        border.width: Theme.line(2)
        border.color: win.enough ? Theme.qsAccent : Theme.qsMuted
    }

    MouseArea {
        anchors.fill: parent
        onPressed: m => { win.a = win.b = Qt.point(m.x, m.y) }
        onPositionChanged: m => {
            win.b = Qt.point(m.x, m.y)
            if (Math.hypot(win.b.x - win.a.x, win.b.y - win.a.y) > 12) win.drawn = true
        }
        onReleased: {
            if (!win.drawn) Recorder.begin(0, 0, win.width, win.height)
            else if (win.enough) Recorder.begin(win.x0, win.y0, win.x1 - win.x0, win.y1 - win.y0)
            else win.drawn = false
        }
        onCanceled: win.drawn = false
    }

    component Pill: Rectangle {
        property alias text: t.text
        width: t.implicitWidth + 36
        height: t.implicitHeight + 22
        radius: Theme.r(height / 2)
        color: Theme.island
        border.width: Theme.line(1)
        border.color: Theme.islandEdge
        Label { id: t; anchors.centerIn: parent; color: Theme.fg; horizontalAlignment: Text.AlignHCenter; font.pixelSize: 16 }
    }
    Pill {
        visible: !win.drawn
        anchors.centerIn: parent
        text: "Dibuja el área con el dedo\nUn toque: toda la pantalla"
    }
    Pill {
        visible: !win.drawn
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 176 }
        text: Recorder.touches ? "Los dedos se ven en el vídeo" : "Los dedos no se ven en el vídeo"
        border.color: Recorder.touches ? Theme.qsAccent : Theme.islandEdge
        opacity: Recorder.touches ? 1 : 0.75
        MouseArea { anchors.fill: parent; onClicked: Recorder.setTouches(!Recorder.touches) }
    }
    Pill {
        visible: !win.drawn
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 110 }
        text: "Cancelar"
        MouseArea { anchors.fill: parent; onClicked: Recorder.choosing = false }
    }
}
