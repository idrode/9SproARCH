// The system's updates, first in the island's list (NotifPage.qml): how many
// packages `pacman -Syu` would update and when it was last looked. A tap
// unfolds them (name, version now -> new, a note for the ones this phone has
// its own build of) with "Comprobar" and "Actualizar", which opens a terminal.
import QtQuick

Rectangle {
    id: card
    property bool open: false
    signal installing()
    property var pageOf: null           // its page: comes in with it (Rise.qml)
    property real k: 1
    opacity: Math.min(1, k)
    transform: Translate { y: 18 * (1 - card.k) }
    Rise { id: rise; item: card; order: 1 }
    Connections { target: card.pageOf; ignoreUnknownSignals: true; function onEntering() { rise.restart() } }

    readonly property bool some: Updates.count > 0
    implicitHeight: col.implicitHeight
    radius: Theme.r(24)
    color: Theme.qsTile
    border { width: Theme.hue(1, Theme.line(0)); color: Theme.hue(Theme.hair, Theme.ink) }
    clip: true

    readonly property string when: {
        if (Updates.checking) return "Comprobando…"
        const t = Updates.checked ? "Comprobado " + Notifs.agoOf(Updates.checked * 1000, Status.now) : "Sin comprobar"
        return Updates.error !== "" ? Updates.error + (Updates.checked ? " · " + t : "") : t
    }

    Column {
        id: col
        width: parent.width

        Item {      // the line always shown
            width: parent.width; height: 72
            Badge { x: 12; anchors.verticalCenter: parent.verticalCenter; size: 46; k: card.k
                    icon: card.some ? "system_update" : "check"; kind: card.some ? "mint" : "dark" }
            Column {
                anchors { left: parent.left; leftMargin: 72; right: arrow.left; verticalCenter: parent.verticalCenter }
                spacing: 1
                Text {
                    width: parent.width
                    text: card.some ? Updates.title(Updates.count) : "Sistema al día"
                    visible: card.some || Updates.checked > 0
                    color: Theme.fg
                    elide: Text.ElideRight
                    font { family: Theme.font; pixelSize: 16; weight: Font.Medium }
                }
                Text {
                    width: parent.width
                    text: card.when
                    color: Updates.error !== "" && !Updates.checking ? Theme.qsError : Theme.qsMuted
                    elide: Text.ElideRight
                    font { family: Theme.font; pixelSize: 12 }
                }
            }
            Icon {
                id: arrow
                anchors { right: parent.right; top: parent.top; bottom: parent.bottom }
                width: 56
                text: "expand_more"
                rotation: card.open ? 180 : 0
                font.pixelSize: 24
                color: Theme.hue(Theme.orange, Theme.qsSoft)
                Behavior on rotation { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
            }
            MouseArea { anchors.fill: parent; onClicked: card.open = !card.open }
        }

        Column {    // unfolded
            x: 14
            width: parent.width - 28
            visible: card.open
            spacing: 8
            Repeater {
                model: card.open ? Updates.packages : []
                Column {
                    required property var modelData
                    width: parent.width
                    Item {
                        width: parent.width; height: 20
                        Text {
                            id: name
                            width: Math.min(implicitWidth, parent.width * 0.45)
                            anchors.verticalCenter: parent.verticalCenter
                            text: modelData.name
                            color: Theme.fg
                            elide: Text.ElideRight
                            font { family: Theme.font; pixelSize: 14; bold: true }
                        }
                        Text {
                            anchors { left: name.right; leftMargin: 10; right: parent.right
                                      verticalCenter: parent.verticalCenter }
                            horizontalAlignment: Text.AlignRight
                            text: modelData.old + " → " + modelData["new"]
                            color: Theme.qsMuted
                            elide: Text.ElideLeft       // the new version is what matters
                            font { family: Theme.font; pixelSize: 12 }
                        }
                    }
                    Text {
                        width: parent.width
                        visible: text !== ""
                        text: modelData.note || ""
                        color: Theme.qsError
                        wrapMode: Text.Wrap
                        font { family: Theme.font; pixelSize: 12 }
                    }
                }
            }
            Row {
                spacing: 10
                Repeater {
                    model: card.some ? ["Comprobar", "Actualizar"] : ["Comprobar"]
                    Rectangle {
                        id: btn
                        required property string modelData
                        readonly property bool main: modelData === "Actualizar"
                        width: card.some ? (col.width - 38) / 2 : col.width - 28
                        height: 50
                        radius: Theme.r(ma.pressed ? 16 : 25)
                        color: main ? (ma.pressed ? Theme.qsWhitePress : Theme.qsMint)
                                    : (ma.pressed ? Theme.qsRowPress : Theme.qsRow)
                        border { width: Theme.hue(1, Theme.line(0)); color: Theme.hue(Theme.hair, Theme.ink) }
                        opacity: !main && Updates.checking ? 0.5 : 1
                        Text {
                            anchors.centerIn: parent
                            text: btn.modelData
                            color: btn.main ? Theme.qsMintInk : Theme.qsRowInk
                            font { family: Theme.font; pixelSize: 16; weight: Font.Medium }
                        }
                        MouseArea {
                            id: ma
                            anchors.fill: parent
                            onClicked: {
                                if (!btn.main) { Updates.check(true); return }
                                Updates.install()
                                card.installing()
                            }
                        }
                    }
                }
            }
            Item { width: 1; height: 6 }
        }
    }
}
