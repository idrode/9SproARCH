// An icon that draws itself (WifiIcon.qml...), or in the "negro" theme the
// same thing as a Material Symbol in thin line. The icon inside takes its
// colour from here: parent.ink.
import QtQuick

Item {
    id: ln
    property string line
    default property alias inner: holder.data
    implicitWidth: 40; implicitHeight: 40
    Item {
        id: holder
        readonly property color ink: ln.parent && ln.parent.ink !== undefined ? ln.parent.ink : "white"
        anchors.fill: parent
        visible: !Theme.mango
    }
    SymIcon { anchors.centerIn: parent; visible: Theme.mango; line: ln.line; size: 40; color: holder.ink }
}
