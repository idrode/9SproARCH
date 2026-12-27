// The power options of the quick settings (QuickPanel.qml), grown out of the
// round power button (GrowPanel.qml): lock, restart, power off.
// Restart and power off ask for a second tap within 3 s, so a stray touch
// cannot do them.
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

    Repeater {
        model: [
            { key: "lock",   icon: "lock-bold",     label: "Bloquear" },
            { key: "reboot", icon: "reboot-bold",   label: "Reiniciar" },
            { key: "off",    icon: "shutdown-bold", label: "Apagar" },
        ]
        delegate: Rectangle {
            id: row
            GlassEdge { sunken: tap.pressed || row.armed; drop: 3; shadow: "#000000" }
            required property var modelData
            readonly property bool armed: pm.confirmKey === modelData.key
            readonly property color ink: armed ? Theme.qsMintInk : Theme.qsRowInk
            width: parent ? parent.width : 0
            height: 62
            radius: pm.square ? (Theme.glass ? 16 : 5) : Theme.r(20)
            color: armed ? Theme.qsArmed : tap.pressed ? Theme.qsRowPress : Theme.qsRow
            border { width: Theme.line(0); color: Theme.ink }
            Behavior on color { ColorAnimation { duration: 140 } }
            SymIcon {
                x: 18; anchors.verticalCenter: parent.verticalCenter
                name: row.modelData.icon; size: 26; color: row.ink
            }
            Label {
                x: 60; anchors.verticalCenter: parent.verticalCenter
                text: row.armed ? "Toca otra vez" : row.modelData.label
                font.pixelSize: 16
                color: row.ink
            }
            MouseArea { id: tap; anchors.fill: parent; enabled: pm.isOpen; onClicked: pm.tap(row.modelData.key) }
        }
    }
}
