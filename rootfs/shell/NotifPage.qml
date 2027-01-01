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
    property bool active: false         // on screen: the rows come in (Rise.qml)
    signal entering()
    onActiveChanged: if (active) entering()
    Component.onCompleted: if (active) entering()
    property bool locked: false         // on the lock screen: only to read

    readonly property var rows: Notifs.list.values.slice().reverse().filter(n => !Notifs.isCall(n) && !(n.hints && n.hints["x-nx769j-updates"]))
    readonly property bool scrolls: flick.interactive
    function showUpdates() { updates.open = true; flick.contentY = 0 }

    width: viewWidth
    implicitHeight: head.height + 14 + flick.height

    Item {
        id: head
        property real k: 1
        width: parent.width; height: 52
        Rise { id: headRise; item: head }
        Connections { target: page; function onEntering() { headRise.restart() } }
        Badge { id: bell; anchors.verticalCenter: parent.verticalCenter; size: 48; k: head.k
                icon: page.rows.length ? "notifications_active" : "notifications"; kind: page.rows.length ? "mint" : "dark" }
        Column {
            anchors { left: bell.right; leftMargin: 14; verticalCenter: parent.verticalCenter }
            Label { text: "Avisos"; font { pixelSize: Theme.pad ? 26 : Theme.hue(17, 24); weight: Theme.pad ? Font.Bold : Theme.hue(Font.Normal, Font.Medium); capitalization: Theme.thin ? Font.AllUppercase : Font.MixedCase; letterSpacing: Theme.thin ? 3 : 0 } }
            Label { visible: page.rows.length > 0; text: page.rows.length + " sin leer"
                    font { pixelSize: 13; weight: Font.Normal } color: Theme.qsMuted }
        }
        Rectangle {
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            visible: page.rows.length > 0
            width: clearRow.implicitWidth + 32; height: 48
            radius: Theme.r(clear.pressed ? 16 : 24)
            Behavior on radius { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
            color: clear.pressed ? Theme.qsRowPress : Theme.qsRow
            border { width: Theme.hue(1, Theme.line(0)); color: Theme.hue(Theme.hair, Theme.ink) }
            Row {
                id: clearRow
                anchors.centerIn: parent
                spacing: 8
                Text { anchors.verticalCenter: parent.verticalCenter; text: "delete_sweep"; color: Theme.qsRowInk; renderType: Text.NativeRendering
                       font { family: Theme.icons; pixelSize: 24; variableAxes: ({ "FILL": Theme.hue(0, 1), "wght": Theme.hue(300, 700), "opsz": 24 }) } }
                Label { anchors.verticalCenter: parent.verticalCenter; text: "Borrar todo"; color: Theme.qsRowInk; font { pixelSize: 14; weight: Theme.hue(Font.Normal, Font.Medium) } }
            }
            MouseArea { id: clear; anchors.fill: parent; onClicked: page.rows.forEach(n => n.dismiss()) }
        }
    }

    Flickable {
        id: flick
        y: head.height + 14
        width: parent.width
        height: Math.min(col.implicitHeight, page.maxHeight - head.height - 14)
        contentHeight: col.implicitHeight
        interactive: contentHeight > height + 1
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.VerticalFlick
        clip: true

        Column {
            id: col
            width: flick.width
            spacing: 12
            UpdatesCard { id: updates; pageOf: page; width: parent.width; visible: !page.locked; onInstalling: page.leave() }
            Column {
                width: parent.width
                spacing: Theme.pick(4, -3)          // neo: the rows share their line
                visible: page.rows.length > 0
            Repeater {
                model: page.rows
                NotifRow {
                    required property var modelData
                    required property int index
                    pageOf: page; order: 2 + index
                    first: index === 0; last: index === page.rows.length - 1
                    width: col.width
                    n: modelData
                    onOpened: if (!page.locked) { Notifs.open(modelData); page.leave() }
                }
            }
            }
            Text {
                width: parent.width; height: 48
                visible: page.rows.length === 0
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                text: "Sin notificaciones"
                color: Theme.qsMuted
                font { family: Theme.font; pixelSize: 15 }
            }
        }
    }
}
