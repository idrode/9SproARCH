// A round button with its name below (call screen).
import QtQuick
import Telefono

Column {
    id: root
    property string icon: ""
    property string label: ""
    property int size: 80
    property bool on: false
    property color back: on ? Theme.fg : Theme.card
    property color ink: on ? "#000000" : Theme.fg
    signal tapped()
    spacing: 10
    opacity: enabled ? 1 : 0.35
    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        width: root.size; height: root.size; radius: root.size / 2
        color: tap.pressed ? Qt.lighter(root.back, 1.25) : root.back
        scale: tap.pressed ? 0.93 : 1
        Behavior on scale { NumberAnimation { duration: 110 } }
        Behavior on color { ColorAnimation { duration: 140 } }
        Sym { anchors.centerIn: parent; text: root.icon; font.pixelSize: root.size * 0.4; color: root.ink; filled: true }
        MouseArea { id: tap; anchors.fill: parent; onClicked: root.tapped() }
    }
    T { visible: root.label !== ""; anchors.horizontalCenter: parent.horizontalCenter; text: root.label; font.pixelSize: 14; color: Theme.fgDim }
}
