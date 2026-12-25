// Choosing an icon: the Nerd Font's, by group or by name.
import QtQuick
import QtQuick.Controls.Basic
import Fondos

Item {
    id: page
    signal chosen(string glyph)
    property string group: "linux"
    readonly property var all: Editor.icons().split("\n").filter(l => l !== "").map(l => l.split(" "))
    readonly property var some: {
        const q = search.text.trim().toLowerCase().replace(/ /g, "_")
        return q === "" ? all.filter(i => i[0] === group) : all.filter(i => i[1].indexOf(q) >= 0)
    }
    Rectangle { anchors.fill: parent; color: Theme.bg }
    Row {
        id: bar
        x: 12; y: 14; spacing: 10
        Pill { icon: "arrow_back"; onClicked: stack.pop() }
        Rectangle {
            width: page.width - 24 - 56; height: 48; radius: 24; color: Theme.field
            TextField {
                id: search
                anchors { fill: parent; leftMargin: 18; rightMargin: 18 }
                background: null; color: Theme.fg; font.family: Theme.font; font.pixelSize: 15
                placeholderText: "Buscar, en inglés: skull, cat, heart…"; placeholderTextColor: Theme.fgFaint
                verticalAlignment: TextInput.AlignVCenter
                inputMethodHints: Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
            }
        }
    }
    Row {
        id: groups
        anchors { top: bar.bottom; topMargin: 10; horizontalCenter: parent.horizontalCenter }
        spacing: 8
        Repeater {
            model: [["linux", "Linux"], ["dev", "Código"], ["weather", "Tiempo"], ["all", "Todos los demás"]]
            Pill {
                required property var modelData
                text: modelData[1]; on: search.text === "" && page.group === modelData[0]
                onClicked: { search.text = ""; page.group = modelData[0]; grid.positionViewAtBeginning() }
            }
        }
    }
    GridView {
        id: grid
        anchors { top: groups.bottom; topMargin: 12; left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 9 }
        clip: true
        cellWidth: Math.floor((width - 9) / 5); cellHeight: 112
        model: page.some
        delegate: Item {
            id: cell
            required property var modelData
            width: grid.cellWidth; height: grid.cellHeight
            readonly property string glyph: String.fromCodePoint(parseInt(modelData[2], 16))
            Rectangle { anchors { fill: parent; margins: 4 } radius: 18; color: tap.pressed ? Theme.cardPress : Theme.card }
            T { x: 0; y: 10; width: parent.width; height: 60; horizontalAlignment: Text.AlignHCenter; text: cell.glyph; font.family: "CaskaydiaCove NF"; font.pixelSize: 42 }
            T { x: 8; y: 74; width: parent.width - 16; height: 24; horizontalAlignment: Text.AlignHCenter; text: cell.modelData[1].replace(/_/g, " "); font.pixelSize: 11; color: Theme.fgDim; elide: Text.ElideRight }
            MouseArea { id: tap; anchors.fill: parent; onClicked: { page.chosen(cell.glyph); stack.pop() } }
        }
    }
    T { anchors.centerIn: grid; visible: page.some.length === 0; text: "Ningún icono se llama así"; color: Theme.fgDim }
}
