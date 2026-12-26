// The cover of the song playing (Media.qml), cropped to a rounded square; a
// note while there is none. Used by the island, closed and as a player.
import Quickshell.Widgets
import QtQuick

ClippingRectangle {
    id: root
    property real size: 64
    width: size; height: size
    radius: Theme.r(size * 0.22)
    color: Theme.qsTrack

    Icon {
        anchors.centerIn: parent
        text: "music_note"
        font.pixelSize: root.size * 0.55
        visible: img.status !== Image.Ready
    }
    Image {
        id: img
        anchors.fill: parent
        source: Media.lastArt
        sourceSize: Qt.size(root.size * 2, root.size * 2)
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
    }
}
