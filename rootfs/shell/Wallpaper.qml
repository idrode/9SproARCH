// The wallpaper, drawn by Quickshell itself (no hyprpaper: one process
// less on the phone, and the change cross-fades). A full-screen layer at
// the bottom (WlrLayer.Background) with the image cropped to fill the
// screen (like hyprpaper's `fit_mode = cover`). The file is
// Status.wallpaper in ~/Pictures/wallpapers; chosen in the island
// (WallpaperPage.qml). Nothing chosen: black.
//
// Two Images take turns. Every change (another wallpaper, or the screen
// rotating) loads into the hidden one: decoded asynchronously and
// cropped to the screen's size in pixels, then it fades in over the one
// on screen, and only then is the old one emptied. So there is never a
// black frame, a stale wallpaper never shows through, and a rotation
// cross-fades from the old crop (stretched for a moment) to the new one
// instead of jumping.
//
// One with an animation, .live/<its file name>.mp4 there (made by Fondos),
// moves: LiveWallpaper.qml over the still picture. Only while the home
// screen shows: not under an app, nor locked (the screen is never off
// for long without the lock).
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import QtQuick
import Qt.labs.folderlistmodel

PanelWindow {
    id: root

    anchors { top: true; bottom: true; left: true; right: true }
    color: "#000000"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Background
    WlrLayershell.namespace: "nx769j-wallpaper"
    TouchLog { name: "nx769j-wallpaper" }   // press log (TouchLog.qml)
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    mask: Region {}                 // never takes a touch

    readonly property string source: Status.wallpaper === "" ? ""
                                   : "file://" + Status.wallDir + "/" + Status.wallpaper
    readonly property real dpr: (screen && screen.devicePixelRatio) ? screen.devicePixelRatio : 2

    property bool locked: false     // shell.qml: the island knows
    FolderListModel {
        id: lives
        folder: "file://" + Status.wallDir + "/.live"
        nameFilters: ["*.mp4"]
        showDirs: false
    }
    readonly property url live: {
        const f = Status.wallpaper === "" ? "" : "file://" + Status.wallDir + "/.live/" + encodeURIComponent(Status.wallpaper) + ".mp4"
        return f !== "" && lives.count > 0 && lives.indexOf(f) >= 0 ? f : ""
    }

    property int front: 0           // which Image is on screen
    readonly property Image shown: front === 0 ? a : b
    readonly property Image hidden: front === 0 ? b : a
    property int fadeMs: 450

    function load(ms) {
        if (width <= 0 || height <= 0) return
        if (fadeIn.running) {                      // finish the last change first
            fadeIn.complete()
            hidden.source = ""
            hidden.opacity = 0
        }
        fadeMs = ms
        const next = hidden
        next.source = ""
        next.opacity = 0
        next.z = 1
        shown.z = 0
        // decode straight to the screen's size: crisp, and no bigger than needed
        next.sourceSize = Qt.size(Math.round(width * dpr), Math.round(height * dpr))
        next.source = source
        if (source === "") swap()
    }
    function swap() {
        fadeIn.target = hidden
        fadeIn.duration = fadeMs
        front = 1 - front
        fadeIn.restart()
    }
    function ready(img) {
        if (img === hidden && img.opacity === 0 && img.source !== "" &&
            (img.status === Image.Ready || img.status === Image.Error)) swap()
    }

    onSourceChanged: load(450)
    // rotation: width and height change one after the other, wait for both
    onWidthChanged: resized.restart()
    onHeightChanged: resized.restart()
    Timer { id: resized; interval: 60; onTriggered: root.load(280) }

    NeoPattern { anchors.fill: parent; visible: Theme.neo && Status.wallpaper === "" }

    Image {
        id: a
        anchors.fill: parent
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: false
        opacity: 0
        onStatusChanged: root.ready(a)
    }
    Image {
        id: b
        anchors.fill: parent
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: false
        opacity: 0
        onStatusChanged: root.ready(b)
    }
    Loader {
        anchors.fill: parent
        z: 2
        active: root.live.toString() !== ""
        source: "LiveWallpaper.qml"
        onLoaded: {
            item.playing = Qt.binding(() => !root.locked && !Status.hasWindows(Hyprland.focusedWorkspace))
            item.file = Qt.binding(() => root.live)
        }
    }
    NumberAnimation {
        id: fadeIn
        property: "opacity"; to: 1
        easing.type: Easing.OutCubic
        // the old one is under the new one at full opacity: empty it now
        onFinished: { root.hidden.source = ""; root.hidden.opacity = 0 }
    }

    Component.onCompleted: load(0)
}
