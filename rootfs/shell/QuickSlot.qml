// A place for a button in the quick settings (QuickPanel.qml): loads the one
// that QuickOrder.qml puts there, reports its drag to the panel, and during a
// drag draws it where it would end up (shownAt).
import QtQuick
import QtQuick.Layouts

Item {
    id: ts
    required property var qp       // the QuickPanel
    required property int index
    property int first: 0
    readonly property int place: first + index
    readonly property string tileId: QuickOrder.ids[place] ?? ""
    readonly property Item tile: ld.item
    readonly property point shift: {
        const to = ts.qp.shownAt(place), a = ts.qp.dragPlaces[place], b = ts.qp.dragPlaces[to]
        return to !== place && a && b ? Qt.point(b.x - a.x, b.y - a.y) : Qt.point(0, 0)
    }
    Layout.fillWidth: true
    implicitHeight: ld.item ? ld.item.implicitHeight : 0
    z: ts.qp.dragId === tileId ? 1 : 0
    opacity: ts.qp.dragOn && ts.qp.dragId === tileId ? 0 : 1     // the ghost is it
    Loader {
        id: ld
        anchors.fill: parent
        sourceComponent: ts.qp.tileComponent(tileId)
        onLoaded: item.movable = true
        transform: Translate {
            x: ts.shift.x; y: ts.shift.y
            Behavior on x { enabled: ts.qp.dragOn; NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
            Behavior on y { enabled: ts.qp.dragOn; NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
        }
    }
    Connections {
        target: ld.item
        function onDragBegin(p) { ts.qp.tileBegin(ts.tileId, p) }
        function onDragMove(p)  { ts.qp.tileMove(p) }
        function onDragEnd()    { ts.qp.tileEnd() }
        function onDragCancel() { ts.qp.tileCancel() }
    }
}
