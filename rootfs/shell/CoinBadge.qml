// A coin's icon, round, as in hyperV; its letter on its colour while there
// is none. The icons are the app's own (Crypto.qml, needIcon). Used by the
// price widgets, the sheet that makes them and the closed island.
import QtQuick

Item {
    id: root
    property string base: ""
    property real size: 26
    width: size; height: size
    onBaseChanged: Crypto.needIcon(base)
    Component.onCompleted: Crypto.needIcon(base)

    Rectangle {
        anchors.fill: parent
        radius: width / 2
        color: Crypto.coinColor(root.base)
        visible: img.status !== Image.Ready
        Label { anchors.centerIn: parent; text: root.base.charAt(0).toUpperCase(); font.pixelSize: root.size * 0.5; font.weight: Font.Bold; color: "#ffffff" }
    }
    Image {
        id: img
        anchors.fill: parent
        source: Crypto.icons[root.base] ? "file://" + Crypto.iconDir + root.base + ".png" : ""
        fillMode: Image.PreserveAspectFit
        smooth: true; mipmap: true
        asynchronous: true
    }
}
