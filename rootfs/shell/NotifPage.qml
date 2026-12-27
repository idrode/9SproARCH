// The island's notices page: the system's updates (UpdatesCard.qml) and the
// notifications not yet closed, the newest first (NotifRow.qml), with a
// button to drop them all. Longer than `maxHeight` it scrolls, and `scrolls`
// tells the island not to take the drag as "close the card".
import QtQuick

Item {
    id: page
    property real viewWidth: 500
    property real maxHeight: 560
    signal leave()                      // something was opened: close the island
    property bool locked: false         // on the lock screen: only to read

    readonly property var rows: Notifs.list.values.slice().reverse().filter(n => !Notifs.isCall(n) && !(n.hints && n.hints["x-nx769j-updates"]))
    readonly property bool scrolls: flick.interactive
    function showUpdates() { updates.open = true; flick.contentY = 0 }

    width: viewWidth
    implicitHeight: head.height + 10 + flick.height

    Item {
        id: head
        width: parent.width; height: 34
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: "Avisos"
            color: Theme.fg
            font { family: Theme.barFont; pixelSize: 20; bold: true }
        }
        Rectangle {
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            visible: page.rows.length > 0
            width: clearText.implicitWidth + 28; height: 34
            radius: Theme.r(17)
            color: clear.pressed ? Theme.qsRowPress : Theme.qsRow
            border { width: Theme.line(0); color: Theme.ink }
            Text {
                id: clearText
                anchors.centerIn: parent
                text: "Borrar todo"
                color: Theme.qsRowInk
                font { family: Theme.barFont; pixelSize: 13 }
            }
            MouseArea {
                id: clear
                anchors { fill: parent; margins: -5 }
                onClicked: page.rows.forEach(n => n.dismiss())
            }
        }
    }

    Flickable {
        id: flick
        y: head.height + 10
        width: parent.width
        height: Math.min(col.implicitHeight, page.maxHeight - head.height - 10)
        contentHeight: col.implicitHeight
        interactive: contentHeight > height + 1
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.VerticalFlick
        clip: true

        Column {
            id: col
            width: flick.width
            spacing: 8
            UpdatesCard { id: updates; width: parent.width; visible: !page.locked; onInstalling: page.leave() }
            Repeater {
                model: page.rows
                NotifRow {
                    required property var modelData
                    width: col.width
                    n: modelData
                    onOpened: if (!page.locked) { Notifs.open(modelData); page.leave() }
                }
            }
            Text {
                width: parent.width; height: 40
                visible: page.rows.length === 0
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                text: "Sin notificaciones"
                color: Theme.qsMuted
                font { family: Theme.barFont; pixelSize: 14 }
            }
        }
    }
}
