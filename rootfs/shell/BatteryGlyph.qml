// A drawn battery, so the fill follows the exact level.
import QtQuick

Item {
    id: root
    property real scale_: 1
    implicitWidth: 25 * scale_
    implicitHeight: 12 * scale_

    Rectangle {
        id: body
        width: 22 * root.scale_; height: 12 * root.scale_; radius: 3.5 * root.scale_
        color: "transparent"
        border.color: Theme.fgDim
        border.width: 1.2
        Rectangle {
            x: 2; y: 2
            height: parent.height - 4
            width: Math.max(1, (parent.width - 4) * Status.batteryPct / 100)
            radius: 2 * root.scale_
            color: Status.charging ? Theme.ok
                 : Status.batteryPct <= 15 ? Theme.accent
                 : Theme.fg
            Behavior on width { NumberAnimation { duration: Theme.animNormal; easing.type: Easing.OutCubic } }
        }
    }
    Rectangle {   // the tip
        x: body.width + 1; width: 2 * root.scale_; height: 5 * root.scale_; radius: 1
        anchors.verticalCenter: body.verticalCenter
        color: Theme.fgDim
    }
}
