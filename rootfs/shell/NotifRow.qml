// One notification in the island's list (NotifPage.qml): icon, app and how
// long ago, title, two lines of text, × to drop it. A tap does what the
// banner's tap does (Android: opens the app).
import QtQuick

Rectangle {
    id: row
    property var n: null
    signal opened()

    readonly property bool press: tap.pressed
    implicitHeight: Math.max(60, texts.implicitHeight + 20)
    radius: Theme.r(18)
    color: press ? Theme.qsRowPress : Theme.pick("#141716", "#ffffff")
    border { width: Theme.line(0); color: Theme.ink }

    Image {
        id: icon
        x: 12
        anchors.verticalCenter: parent.verticalCenter
        width: 36; height: 36
        source: Notifs.iconOf(row.n)
        sourceSize { width: 72; height: 72 }
        fillMode: Image.PreserveAspectFit
        visible: status === Image.Ready
    }
    Icon {
        anchors.fill: icon
        visible: !icon.visible
        text: "notifications"
        font.pixelSize: 26
        color: Theme.qsMuted
    }
    Column {
        id: texts
        anchors { left: icon.right; leftMargin: 12; right: drop.left; rightMargin: 4
                  verticalCenter: parent.verticalCenter }
        spacing: 1
        Text {
            width: parent.width
            text: (row.n ? row.n.appName || "" : "") + "  " + Notifs.ago(row.n)
            color: Theme.qsMuted
            elide: Text.ElideRight
            textFormat: Text.PlainText
            font { family: Theme.barFont; pixelSize: 12 }
        }
        Text {
            width: parent.width
            text: row.n ? row.n.summary || "" : ""
            visible: text !== ""
            color: Theme.fg
            elide: Text.ElideRight
            textFormat: Text.PlainText
            font { family: Theme.barFont; pixelSize: 15; bold: true }
        }
        Text {
            width: parent.width
            text: row.n ? row.n.body || "" : ""
            visible: text !== ""
            color: Theme.fg
            wrapMode: Text.Wrap
            maximumLineCount: 2
            elide: Text.ElideRight
            textFormat: Text.PlainText
            font { family: Theme.barFont; pixelSize: 13 }
        }
    }
    MouseArea {
        id: tap
        anchors { fill: parent; rightMargin: drop.width }
        onClicked: row.opened()
    }
    Icon {
        id: drop
        anchors { right: parent.right; top: parent.top; bottom: parent.bottom }
        width: 48
        text: "close"
        font.pixelSize: 20
        color: Theme.qsSoft
        MouseArea { anchors.fill: parent; onClicked: if (row.n) row.n.dismiss() }
    }
}
