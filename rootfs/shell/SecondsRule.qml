// The "negro" theme's clock: a thin rule of 60 marks that fills with the
// seconds, the present one in orange. It only counts while `active`.
import Quickshell
import QtQuick

Item {
    id: sr
    property bool active: false
    implicitWidth: 60 * 4; implicitHeight: 12
    SystemClock { id: clock; precision: SystemClock.Seconds; enabled: sr.active }
    Repeater {
        model: 60
        Rectangle {
            required property int index
            readonly property bool now: index === clock.seconds
            x: index * 4 + 1
            anchors.verticalCenter: parent.verticalCenter
            width: 1.5; height: now ? 12 : index % 15 === 0 ? 8 : 4
            radius: 0.75
            color: now ? Theme.orange : index < clock.seconds ? Theme.sky : "#3dffffff"
        }
    }
}
