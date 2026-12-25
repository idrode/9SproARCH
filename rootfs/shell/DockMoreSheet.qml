// Which apps the dock shows when it slides sideways (DockApps.more): every
// installed app in a grid, a tap puts it in or takes it out. The number on
// an icon is its place in the row. Opened from the dock's "+" (Dock.qml).
import Quickshell
import Quickshell.Wayland
import QtQuick

PanelWindow {
    id: sheet
    property bool open: false
    property var apps: []       // fixed while open, so nothing moves under the finger

    function show() {
        const on = DockApps.more
        const place = e => { const i = on.indexOf(e.id); return i < 0 ? on.length : i }
        apps = DesktopEntries.applications.values
            .filter(e => !e.noDisplay && !DockApps.ids.includes(e.id))
            .sort((a, b) => place(a) - place(b) || a.name.toLowerCase().localeCompare(b.name.toLowerCase()))
        grid.positionViewAtBeginning()
        open = true
    }
    function close() { open = false }

    visible: open
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "nx769j-dock-more"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    TouchLog { name: "nx769j-dock-more" }

    Rectangle {
        anchors.fill: parent
        color: Theme.pick("#000000", Theme.white); opacity: 0.6
        MouseArea { anchors.fill: parent; onClicked: sheet.close() }
    }
    Rectangle {
        id: card
        width: Math.min(parent.width - 20, 540)
        anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: Theme.barHeight + 8
                  bottom: parent.bottom; bottomMargin: Theme.navHeight + 10 }
        radius: Theme.r(32)
        color: Theme.pick("#121214", Theme.white)
        border.width: Theme.line(1); border.color: Theme.edge("#22ffffff")
        MouseArea { anchors.fill: parent }

        Label { x: 20; y: 16; height: 40; text: "Apps del dock"; font.pixelSize: 20; font.weight: Font.DemiBold }
        Label { x: 20; y: 54; text: "Salen al deslizar el dock de lado"; font.pixelSize: 13; color: Theme.fgDim }
        Rectangle {
            anchors { right: parent.right; rightMargin: 16; top: parent.top; topMargin: 16 }
            width: 96; height: 40; radius: Theme.r(20)
            color: Theme.qsMint
            border.width: Theme.line(0); border.color: Theme.ink
            Label { anchors.centerIn: parent; text: "Listo"; font.pixelSize: 15; font.weight: Font.DemiBold; color: Theme.qsMintInk }
            MouseArea { anchors.fill: parent; onClicked: sheet.close() }
        }

        GridView {
            id: grid
            anchors { fill: parent; topMargin: 88; leftMargin: 8; rightMargin: 8; bottomMargin: 14 }
            cellWidth: width / 4
            cellHeight: 118
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            model: sheet.apps

            delegate: Item {
                id: cell
                required property var modelData
                readonly property int place: DockApps.more.indexOf(modelData.id)
                width: grid.cellWidth
                height: grid.cellHeight

                Column {
                    anchors.centerIn: parent
                    spacing: 6
                    scale: touch.pressed ? 0.88 : 1
                    Behavior on scale { NumberAnimation { duration: Theme.animFast; easing.type: Easing.OutCubic } }
                    AppIcon {
                        anchors.horizontalCenter: parent.horizontalCenter
                        implicitWidth: 72
                        icon: cell.modelData.icon
                        opacity: cell.place >= 0 ? 1 : 0.45
                        Behavior on opacity { NumberAnimation { duration: Theme.animFast } }
                        Rectangle {
                            visible: cell.place >= 0
                            anchors { right: parent.right; top: parent.top; margins: -7 }
                            width: 26; height: 26; radius: Theme.r(13)
                            color: Theme.qsMint
                            border.width: Theme.line(0); border.color: Theme.ink
                            Label { anchors.centerIn: parent; text: cell.place + 1; font.pixelSize: 13; font.weight: Font.DemiBold; color: Theme.qsMintInk }
                        }
                    }
                    Label {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: grid.cellWidth - 8
                        horizontalAlignment: Text.AlignHCenter
                        text: cell.modelData.name
                        font.pixelSize: 11
                        elide: Text.ElideRight
                    }
                }
                MouseArea { id: touch; anchors.fill: parent; onClicked: DockApps.toggleMore(cell.modelData.id) }
            }
        }
    }
}
