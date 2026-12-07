// Quick settings button (QuickPanel.qml): a rounded square with an icon
// and a short label inside. On: white with dark (#121212) icon and text;
// off: dark tile, white. Informational/unavailable ones are dimmed.
// dots: draws the Tailscale mark (3x3 dots) instead of the icon.
import QtQuick

Rectangle {
    id: tile
    property string icon
    property string label
    property bool active: false
    property bool available: true    // false: no backend yet, dimmed
    property bool dots: false
    property bool alwaysWhite: false // action buttons (power): white like "on"
    property bool danger: false      // armed power button: red
    property real stretch: 0         // extra height while the panel is pulled past its end
    signal tapped()

    readonly property bool lit: active || alwaysWhite
    readonly property color ink: lit && !danger ? Theme.btnOnText : Theme.fg

    implicitHeight: Math.max(70, width) + stretch   // square (width set by the grid)
    radius: 26
    color: danger ? Theme.accent : lit ? Theme.btnOn : Theme.tile
    Behavior on color { ColorAnimation { duration: Theme.animNormal } }
    opacity: available ? 1 : 0.45
    scale: tap.pressed ? 0.93 : 1
    Behavior on scale { NumberAnimation { duration: Theme.animFast; easing.type: Easing.OutCubic } }

    Column {
        anchors.centerIn: parent
        spacing: 8
        Icon {
            visible: !tile.dots
            anchors.horizontalCenter: parent.horizontalCenter
            text: tile.icon
            font.pixelSize: 30
            color: tile.ink
            Behavior on color { ColorAnimation { duration: Theme.animNormal } }
        }
        Grid {      // Tailscale: dim top row, bright middle row, bright centre below
            visible: tile.dots
            anchors.horizontalCenter: parent.horizontalCenter
            columns: 3; spacing: 3
            Repeater {
                model: [0, 0, 0, 1, 1, 1, 0, 1, 0]
                Rectangle {
                    required property int modelData
                    width: 7; height: 7; radius: 3.5
                    color: tile.ink
                    opacity: modelData ? 1 : 0.35
                }
            }
        }
        Label {
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.min(implicitWidth, tile.width - 10)
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
            text: tile.label
            font.pixelSize: 12
            font.weight: Font.DemiBold
            color: tile.ink
            Behavior on color { ColorAnimation { duration: Theme.animNormal } }
        }
    }
    TapHandler {
        id: tap
        enabled: tile.available
        onTapped: tile.tapped()
    }
}
