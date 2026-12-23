// A rounded button: icon and / or text.
import QtQuick
import Fondos

Rectangle {
    id: root
    property string icon: ""
    property string text: ""
    property bool on: false
    signal clicked()
    implicitWidth: row.implicitWidth + (text === "" ? 24 : 32); implicitHeight: 48
    radius: height / 2
    opacity: enabled ? 1 : 0.35
    color: on ? Theme.accent : tap.pressed ? Theme.cardPress : Theme.card
    Row {
        id: row
        anchors.centerIn: parent
        spacing: 7
        Sym { visible: root.icon !== ""; anchors.verticalCenter: parent.verticalCenter; text: root.icon; font.pixelSize: 22; color: root.on ? Theme.accentInk : Theme.fg }
        T { visible: root.text !== ""; anchors.verticalCenter: parent.verticalCenter; text: root.text; font.pixelSize: 14; font.weight: Font.Medium; color: root.on ? Theme.accentInk : Theme.fg }
    }
    MouseArea { id: tap; anchors.fill: parent; onClicked: root.clicked() }
}
