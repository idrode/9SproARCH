// A black spot over the front camera while it is in use. The camera is
// under the panel (top centre, held upright): lit pixels over it shine into
// it and leave a grid and a veil of colour in the whole picture. Measured
// with white strips: nearly all of that light comes from a circle of about
// 15 px, this one is a little larger.
//
// The camera service says when: /run/braun/front is 1 while the front
// camera streams (braun, session.rs). It takes no touches.
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQuick

PanelWindow {
    id: root

    readonly property int spot: 44          // diameter
    readonly property int depth: 30         // its centre, from the panel's top edge
    property bool inUse: false
    // the wl_output transform (nx769j-rotate): which edge the camera is at
    property int turn: 0

    FileView {
        path: "/run/braun/front"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.inUse = text().trim() === "1"
        onLoadFailed: root.inUse = false
    }
    FileView {
        id: rotation
        path: Quickshell.env("XDG_RUNTIME_DIR") + "/nx769j-rotation"
        printErrors: false
        onLoaded: root.turn = parseInt(text()) || 0
        onLoadFailed: root.turn = 0
    }
    // written before the screen turns
    onInUseChanged: rotation.reload()
    Connections {
        target: root.screen
        function onWidthChanged() { rotation.reload() }
        function onHeightChanged() { rotation.reload() }
    }

    visible: inUse
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "nx769j-camera-cover"
    mask: Region {}

    // a window as small as the spot, in the middle of the camera's edge
    implicitWidth: spot
    implicitHeight: spot
    anchors {
        top: root.turn === 0
        bottom: root.turn === 2
        left: root.turn === 3
        right: root.turn === 1
    }
    margins {
        top: root.turn === 0 ? depth - spot / 2 : 0
        bottom: root.turn === 2 ? depth - spot / 2 : 0
        left: root.turn === 3 ? depth - spot / 2 : 0
        right: root.turn === 1 ? depth - spot / 2 : 0
    }

    Rectangle { anchors.fill: parent; radius: width / 2; color: "black" }
}
