// Quick settings button (QuickPanel.qml): a rounded square with an icon
// (icon = a MacTahoe symbolic icon name, see SymIcon.qml and icons/)
// and a short label inside, a little wider than tall, bordered in its ink colour. Off: oval; on: a
// rounded square (the corners animate). On: white with dark (#121212) icon and text;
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

    // a little wider than tall (width set by the grid)
    implicitHeight: Math.max(70, Math.round(width * 0.74)) + stretch
    // off: oval (fully rounded); on: morphs into a rounded square
    radius: lit ? 26 : Math.min(width, height) / 2
    // border in the same colour as the icon and text: swaps with them
    border.width: 1.5
    border.color: ink
    Behavior on border.color { ColorAnimation { duration: Theme.animNormal } }
    Behavior on radius { NumberAnimation { duration: Theme.animNormal; easing.type: Easing.OutCubic } }
    color: danger ? Theme.accent : lit ? Theme.btnOn : Theme.tile
    Behavior on color { ColorAnimation { duration: Theme.animNormal } }
    opacity: (available ? 1 : 0.45) * Math.min(1, pop * 1.6)

    // Unfolding: when its row appears (shownIn), it pops in elastically (750 ms)
    // (grows past its size and settles), each tile a little (70 ms) after the one
    // before (order), so a stage unfolds as a wave.
    property bool shownIn: true
    property int order: 0
    // no binding: it would jump back to 1 right after the restart below,
    // and the delayed tiles would then animate from 1 to 1 (no pop)
    property real pop: 0
    Component.onCompleted: pop = shownIn ? 1 : 0
    onShownInChanged: {
        if (shownIn) { popOut.stop(); popIn.restart() }
        else { popIn.stop(); popOut.restart() }
    }
    SequentialAnimation {
        id: popIn
        PropertyAction { target: tile; property: "pop"; value: 0 }
        PauseAnimation { duration: tile.order * 70 }
        // fixed duration (a spring's speed is hard to tune): grows past
        // its size and settles back, elastic
        NumberAnimation { target: tile; property: "pop"; from: 0; to: 1
                          duration: 750; easing.type: Easing.OutBack; easing.overshoot: 2.2 }
    }
    NumberAnimation { id: popOut; target: tile; property: "pop"; to: 0
                      duration: 220; easing.type: Easing.InCubic }
    transform: [
        Scale {
            origin.x: tile.width / 2; origin.y: tile.height / 2
            xScale: 0.55 + 0.45 * tile.pop
            yScale: 0.55 + 0.45 * tile.pop
        },
        Translate { y: (1 - tile.pop) * -18 }
    ]
    scale: tap.pressed ? 0.93 : 1
    Behavior on scale { NumberAnimation { duration: Theme.animFast; easing.type: Easing.OutCubic } }

    Column {
        anchors.centerIn: parent
        spacing: 8
        SymIcon {
            visible: !tile.dots
            anchors.horizontalCenter: parent.horizontalCenter
            name: tile.icon
            size: 28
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
