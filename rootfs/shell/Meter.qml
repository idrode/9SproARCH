// A labelled bar for the island's system card: icon, name, figures on the
// right, fill below (green, orange past 60 %, red past 85 %; with `good`,
// as for the battery, red only under 20 %).
import QtQuick
import QtQuick.Layouts

ColumnLayout {
    property string icon
    property string title
    property string detail
    property real value: 0
    property bool good: false       // battery: full is good (green)
    Layout.fillWidth: true
    spacing: 6
    RowLayout {
        Layout.fillWidth: true
        Icon { text: icon; font.pixelSize: 17 }
        Label { text: title; font.pixelSize: 13 }
        Item { Layout.fillWidth: true }
        Label { text: detail; font.pixelSize: 12; color: Theme.fgDim }
    }
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: 8
        radius: 4
        color: Theme.tile
        Rectangle {
            readonly property real v: Math.max(0, Math.min(1, value))
            width: parent.width * v
            height: parent.height
            radius: 4
            color: good ? (v < 0.2 ? Theme.accent : Theme.ok)
                        : (v > 0.85 ? Theme.accent : v > 0.6 ? Theme.warn : Theme.ok)
            Behavior on width { NumberAnimation { duration: 400; easing.type: Easing.OutCubic } }
        }
    }
}
