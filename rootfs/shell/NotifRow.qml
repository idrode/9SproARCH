// One notification in the island's list (NotifPage.qml): icon, app and how
// long ago, title, two lines of text, × to drop it. A tap does what the
// banner's tap does (Android: opens the app).
import QtQuick

Rectangle {
    id: row
    property var n: null
    signal opened()
    property var pageOf: null           // its page: comes in with it (Rise.qml)
    property int order: 0
    property bool first: true           // of the block of rows: the big corners
    property bool last: true
    property real k: 1
    opacity: Math.min(1, k)
    transform: Translate { y: 18 * (1 - row.k) }
    Rise { id: rise; item: row; order: row.order }
    Connections { target: row.pageOf; ignoreUnknownSignals: true; function onEntering() { rise.restart() } }

    readonly property bool press: tap.pressed
    implicitHeight: Math.max(72, texts.implicitHeight + 24)
    topLeftRadius: Theme.r(first || press ? 24 : 8); topRightRadius: topLeftRadius
    bottomLeftRadius: Theme.r(last || press ? 24 : 8); bottomRightRadius: bottomLeftRadius
    Behavior on topLeftRadius { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
    Behavior on bottomLeftRadius { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
    color: press ? Theme.qsRowPress : Theme.qsTile
    border { width: Theme.hue(1, Theme.line(0)); color: Theme.hue(Theme.hair, Theme.ink) }

    Image {
        id: icon
        x: 12
        anchors.verticalCenter: parent.verticalCenter
        width: 46; height: 46
        source: Notifs.iconOf(row.n)
        sourceSize { width: 92; height: 92 }
        fillMode: Image.PreserveAspectFit
        visible: status === Image.Ready
        scale: 0.4 + 0.6 * row.k
    }
    Badge { x: 12; anchors.verticalCenter: parent.verticalCenter; visible: !icon.visible; size: 46; icon: "chat_bubble"; kind: "white"; k: row.k; pressed: row.press }
    Column {
        id: texts
        anchors { left: icon.right; leftMargin: 12; right: drop.left; rightMargin: 4
                  verticalCenter: parent.verticalCenter }
        spacing: 1
        Text {
            width: parent.width
            text: (row.n ? row.n.appName || "" : "") + "  " + Notifs.ago(row.n)
            color: Theme.hue(Theme.sky, Theme.qsMuted)
            elide: Text.ElideRight
            textFormat: Text.PlainText
            font { family: Theme.font; pixelSize: 12 }
        }
        Text {
            width: parent.width
            text: row.n ? row.n.summary || "" : ""
            visible: text !== ""
            color: Theme.fg
            elide: Text.ElideRight
            textFormat: Text.PlainText
            font { family: Theme.font; pixelSize: 16; weight: Font.Medium }
        }
        Text {
            width: parent.width
            text: row.n ? row.n.body || "" : ""
            visible: text !== ""
            color: Theme.hue("#b8ffffff", Theme.fg)
            wrapMode: Text.Wrap
            maximumLineCount: 2
            elide: Text.ElideRight
            textFormat: Text.PlainText
            font { family: Theme.font; pixelSize: 13 }
        }
    }
    MouseArea {
        id: tap
        anchors { fill: parent; rightMargin: drop.width }
        onClicked: row.opened()
    }
    Item {
        id: drop
        anchors { right: parent.right; top: parent.top; bottom: parent.bottom }
        width: 56
        Rectangle {
            anchors.centerIn: parent
            width: 36; height: 36; radius: Theme.r(dropTap.pressed ? 18 : 12)
            color: dropTap.pressed ? Theme.qsRowPress : Theme.hue("transparent", Theme.pick("#3a3a3c", "#ffffff"))
            border { width: Theme.hue(1, Theme.line(0)); color: Theme.hue(Theme.hair, Theme.ink) }
            Text { anchors.centerIn: parent; text: "close"; color: Theme.qsRowInk; renderType: Text.NativeRendering
                   font { family: Theme.icons; pixelSize: 21; variableAxes: ({ "wght": Theme.hue(300, 700), "opsz": 24 }) } }
        }
        MouseArea { id: dropTap; anchors.fill: parent; onClicked: if (row.n) row.n.dismiss() }
    }
}
