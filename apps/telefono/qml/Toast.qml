// A short message at the bottom.
import QtQuick
import Telefono

Rectangle {
    id: box
    property int room: 40
    function show(t) { label.text = t; opacity = 1; timer.restart() }
    anchors { bottom: parent.bottom; bottomMargin: room; horizontalCenter: parent.horizontalCenter }
    width: label.width + 40; height: label.implicitHeight + 24
    radius: 22; z: 100
    color: "#2c2c30"
    opacity: 0; visible: opacity > 0
    Behavior on opacity { NumberAnimation { duration: 200 } }
    T {
        id: label
        anchors.centerIn: parent
        width: Math.min(implicitWidth, box.parent.width - 80)
        wrapMode: Text.Wrap; horizontalAlignment: Text.AlignHCenter
        font.pixelSize: 14
    }
    Timer { id: timer; interval: 2600; onTriggered: box.opacity = 0 }
}
