// Which screen to put a wallpaper on.
import QtQuick
import QtQuick.Controls.Basic
import Fondos

Popup {
    id: root
    signal chosen(string place)
    parent: Overlay.overlay
    x: 16; width: parent ? parent.width - 32 : 500; y: parent ? parent.height - height - 26 : 0
    modal: true; padding: 20
    background: Rectangle { radius: 28; color: Theme.card }
    Overlay.modal: Rectangle { color: "#99000000" }
    contentItem: Column {
        spacing: 10
        T { text: "¿Dónde lo pones?"; width: parent.width; font.pixelSize: 17; font.weight: Font.DemiBold; bottomPadding: 6 }
        Pill { width: parent.width; color: Theme.cardPress; icon: "home"; text: "Escritorio"; onClicked: { root.close(); root.chosen("home") } }
        Pill { width: parent.width; color: Theme.cardPress; icon: "lock"; text: "Bloqueo"; onClicked: { root.close(); root.chosen("lock") } }
        Pill { width: parent.width; on: true; icon: "smartphone"; text: "Los dos"; onClicked: { root.close(); root.chosen("both") } }
    }
}
