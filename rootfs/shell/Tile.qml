// Quick-settings tile: icon, title and a status line. Tapping toggles it,
// unless it is informational (toggleable: false).
import QtQuick
import QtQuick.Layouts

Rectangle {
    id: tile
    property string icon
    property string title
    property string subtitle
    property bool active: false
    property bool toggleable: true
    property real stretch: 0     // extra height while the panel is pulled past its end
    signal toggled()

    implicitHeight: 52 + stretch
    radius: Theme.r(20)
    color: Theme.tile
    // on: blue, faded in over the dark tile
    Rectangle {
        anchors.fill: parent
        radius: parent.radius
        color: Theme.tileOn
        opacity: tile.active ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Theme.animNormal } }
    }
    scale: tap.pressed ? 0.95 : 1
    Behavior on scale { NumberAnimation { duration: Theme.animFast; easing.type: Easing.OutCubic } }

    RowLayout {
        anchors { fill: parent; leftMargin: 14; rightMargin: 12 }
        spacing: 10
        Icon {
            text: tile.icon
            font.pixelSize: 22
            color: Theme.fg
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0
            Label {
                Layout.fillWidth: true
                text: tile.title
                font.pixelSize: 13
                font.weight: Font.DemiBold
                color: Theme.fg
                elide: Text.ElideRight
            }
            Label {
                Layout.fillWidth: true
                visible: text !== ""
                text: tile.subtitle
                font.pixelSize: 11
                font.weight: Font.Normal
                color: tile.active ? "#dcebff" : Theme.fgDim
                elide: Text.ElideRight
            }
        }
    }
    TapHandler {
        id: tap
        enabled: tile.toggleable
        onTapped: tile.toggled()
    }
}
