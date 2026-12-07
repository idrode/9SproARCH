// The wallpaper, drawn by Quickshell itself (no hyprpaper: one process
// less on the phone, and the change cross-fades). A full-screen layer at
// the bottom (WlrLayer.Background) with the image cropped to fill the
// screen (like hyprpaper's `fit_mode = cover`). The file is
// Status.wallpaper in ~/Pictures/wallpapers; chosen in the island
// (WallpaperPicker.qml). Nothing chosen: black.
//
// Two Images take turns: the new one loads under the old (asynchronous,
// decoded at screen size), then fades in over it, so there is never a
// black frame between two wallpapers.
import Quickshell
import Quickshell.Wayland
import QtQuick

PanelWindow {
    id: root

    anchors { top: true; bottom: true; left: true; right: true }
    color: "#000000"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Background
    WlrLayershell.namespace: "nx769j-wallpaper"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    mask: Region {}                 // never takes a touch

    readonly property string source: Status.wallpaper === "" ? ""
                                   : "file://" + Status.wallDir + "/" + Status.wallpaper

    property int front: 0           // which of the two Images is on top
    onSourceChanged: {
        const next = front === 0 ? b : a
        next.opacity = 0
        next.source = source
        if (source === "" || next.status === Image.Ready) swap()
    }
    function swap() {
        const next = front === 0 ? b : a
        next.z = 1
        ;(front === 0 ? a : b).z = 0
        fadeIn.target = next
        fadeIn.restart()
        front = 1 - front
    }

    Image {
        id: a
        anchors.fill: parent
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: false
        sourceSize.width: root.width * 2   // the phone's scale is 2
        onStatusChanged: if (status === Image.Ready && root.front === 1 && opacity === 0) root.swap()
    }
    Image {
        id: b
        anchors.fill: parent
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: false
        opacity: 0
        sourceSize.width: root.width * 2
        onStatusChanged: if (status === Image.Ready && root.front === 0 && opacity === 0) root.swap()
    }
    NumberAnimation { id: fadeIn; property: "opacity"; to: 1; duration: 450; easing.type: Easing.OutCubic }

    Component.onCompleted: { a.source = source; a.opacity = 1 }
}
