// The profile picture (Profile.qml), cut round (square in neo).
import Quickshell.Widgets
import QtQuick

ClippingRectangle {
    id: photo
    property color ink: "#ffffff"        // the figure shown without a picture
    readonly property bool ready: img.status === Image.Ready
    radius: Theme.r(width / 2)
    color: "transparent"
    Image {
        id: img
        anchors.fill: parent
        source: Profile.photo
        cache: false
        sourceSize: Qt.size(width * 2, height * 2)
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        smooth: true
    }
    Icon { anchors.centerIn: parent; visible: img.status === Image.Error || img.status === Image.Null
           renderType: Text.NativeRendering; text: "person"; font.pixelSize: parent.width * 0.7; color: photo.ink }
}
