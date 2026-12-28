// The part of the picture the screen will show: drag, pinch.
import QtQuick
import Fondos

Item {
    id: page
    property url source
    Rectangle { anchors.fill: parent; color: Theme.bg }

    Item {
        id: stage
        readonly property real k: Math.min(page.width / 558, (page.height - 100) / 1240)
        width: 558 * k; height: 1240 * k
        anchors.horizontalCenter: parent.horizontalCenter
        clip: true
        // the smallest that covers the stage
        readonly property real least: Math.max(width / Math.max(1, img.implicitWidth), height / Math.max(1, img.implicitHeight))
        property real zoom: 1
        function hold() {
            img.x = Math.min(0, Math.max(width - img.width, img.x))
            img.y = Math.min(0, Math.max(height - img.height, img.y))
        }
        Image {
            id: img
            source: (Editor.stills, Editor.still(page.source.toString()))
            autoTransform: true
            asynchronous: true
            width: implicitWidth * stage.least * stage.zoom
            height: implicitHeight * stage.least * stage.zoom
            onStatusChanged: if (status === Image.Ready) { x = (stage.width - width) / 2; y = (stage.height - height) / 2 }
        }
        Fingers {
            anchors.fill: parent
            onMoved: (x, y, dx, dy) => { img.x += dx; img.y += dy; stage.hold() }
            onPinched: (f, x, y, dx, dy) => {
                const z = Math.max(1, Math.min(6, stage.zoom * f)), r = z / stage.zoom
                const nx = x - (x - img.x) * r + dx, ny = y - (y - img.y) * r + dy
                stage.zoom = z; img.x = nx; img.y = ny; stage.hold()
            }
        }
    }
    Row {
        anchors { bottom: parent.bottom; bottomMargin: 26; horizontalCenter: parent.horizontalCenter }
        spacing: 10
        Pill { icon: "arrow_back"; onClicked: stack.pop() }
        Pill {
            readonly property bool moves: Editor.moves(page.source.toString())
            icon: moves ? "movie" : "layers"; text: moves ? "Crear animación" : "Separar capas"; on: true
            enabled: img.status === Image.Ready
            onClicked: win.edit(page.source, -img.x / img.width, -img.y / img.height, stage.width / img.width, stage.height / img.height)
        }
    }
    T { anchors.centerIn: parent; visible: img.status === Image.Error; text: "No se pudo abrir la foto" }
    T {
        anchors { top: parent.top; topMargin: 16; horizontalCenter: parent.horizontalCenter }
        visible: img.status !== Image.Ready && img.status !== Image.Error
        text: "Abriendo…"; color: Theme.fgDim
    }
}
