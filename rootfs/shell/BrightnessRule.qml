// The "negro" theme's brightness bar, under the clock of the quick settings: a thin rule
// of 60 marks filled up to the level, the one at the level in orange. A sideways slide on
// it moves the level with the finger; a tap does nothing (QuickPanelCard.qml).
import QtQuick

Item {
    id: br
    readonly property int level: Math.round(Math.max(0, Math.min(1, Status.brightness)) * 59)
    implicitWidth: 60 * 4; implicitHeight: 12
    Repeater {
        model: 60
        Rectangle {
            required property int index
            readonly property bool now: index === br.level
            x: index * 4 + 1
            anchors.verticalCenter: parent.verticalCenter
            width: 1.5; height: now ? (drag.active ? 20 : 12) : index % 15 === 0 ? 8 : 4
            radius: 0.75
            color: now ? Theme.orange : index < br.level ? Theme.sky : "#3dffffff"
            Behavior on height { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
        }
    }
    Item {      // what the finger finds: taller and wider than the marks
        anchors { fill: parent; margins: -18; leftMargin: -30; rightMargin: -30 }
        DragHandler {
            id: drag
            property real b0: 0
            target: null
            yAxis.enabled: false        // up and down it is the panel's (QuickDrag.qml)
            dragThreshold: 6
            onActiveChanged: if (active) b0 = Status.brightness
            onActiveTranslationChanged: if (active)
                Status.setBrightness(Math.max(0, Math.min(1, b0 + activeTranslation.x / (59 * 4))))
        }
    }
}
