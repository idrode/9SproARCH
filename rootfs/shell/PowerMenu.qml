// The power options of the quick settings (QuickPanel.qml), grown out of the
// round power button (GrowPanel.qml): lock, restart, power off; three big
// buttons side by side, icons only.
// Restart and power off ask for a second tap within 3 s, so a stray touch
// cannot do them: the one waiting gets wider and mint, the others make room.
import QtQuick

GrowPanel {
    id: pm
    toLeft: true
    signal chosen(string key)       // "lock", "reboot", "off"

    property string confirmKey: ""
    onIsOpenChanged: confirmKey = ""
    function tap(key) {
        if (key !== "lock" && confirmKey !== key) { confirmKey = key; disarm.restart(); return }
        confirmKey = ""
        chosen(key)
    }
    Item { Timer { id: disarm; interval: 3000; onTriggered: pm.confirmKey = "" } visible: false }

    Row {
        id: keys
        width: parent.width
        spacing: 10
        readonly property real room: width - 2 * spacing
        Repeater {
            model: [
                { key: "lock",   icon: "lock-bold", line: "lock" },
                { key: "reboot", icon: "reboot-bold", line: "restart_alt" },
                { key: "off",    icon: "shutdown-bold", line: "power_settings_new" },
            ]
            delegate: Item {
                id: opt
                required property var modelData
                required property int index
                property real k: 1
                readonly property bool armed: pm.confirmKey === modelData.key
                readonly property bool white: modelData.key === "lock"
                readonly property color ink: Theme.mango && !armed ? (modelData.key === "off" ? Theme.orange : Theme.tone("#ffffff")) : armed || white ? "#101012" : Theme.qsRowInk
                width: keys.room * (pm.confirmKey === "" ? 1 / 3 : armed ? 0.44 : 0.28)
                Behavior on width { NumberAnimation { duration: 260; easing.type: Easing.OutBack } }
                height: 88
                opacity: Math.min(1, k)
                Rise { id: rise; item: opt; order: opt.index; wait: 120 }
                Connections { target: pm; function onEntering() { rise.restart() } }

                Rectangle {
                    id: face
                    anchors.fill: parent
                    radius: Theme.r(Theme.mango ? (opt.armed ? 22 : height / 2) : (tap.pressed ? 44 : opt.armed ? 24 : 30))
                    Behavior on radius { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                    color: opt.armed ? Theme.qsArmed : opt.white && !Theme.mango ? (tap.pressed ? Theme.qsWhitePress : Theme.qsWhite)
                         : tap.pressed ? Theme.qsRowPress : Theme.qsRow
                    Behavior on color { ColorAnimation { duration: 140 } }
                    border { width: Theme.hue(1, Theme.line(0)); color: Theme.hue(Theme.hair, Theme.ink) }
                    scale: 0.6 + 0.4 * opt.k
                    SymIcon {
                        anchors.centerIn: parent
                        name: opt.modelData.icon; line: opt.modelData.line; size: Theme.hue(32, 38); color: opt.ink
                        scale: opt.armed ? 1.12 : 1
                        Behavior on scale { NumberAnimation { duration: 260; easing.type: Easing.OutBack } }
                    }
                }
                MouseArea { id: tap; anchors.fill: parent; enabled: pm.isOpen; onClicked: pm.tap(opt.modelData.key) }
            }
        }
    }
}
