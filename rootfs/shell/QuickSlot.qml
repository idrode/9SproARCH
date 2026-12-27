// A place for a button in the quick settings (QuickPanel.qml, QuickPanelCard.qml):
// takes in the one that QuickOrder.qml puts there, reports its drag to the
// panel, and during a drag draws it where it would end up (shownAt). The
// buttons are made once and handed from place to place (tileObject), so a
// change of order moves them without drawing any of them again.
import QtQuick
import QtQuick.Layouts

Item {
    id: ts
    required property var qp       // the QuickPanel
    required property int index
    property int first: 0
    readonly property int place: first + index
    readonly property string tileId: QuickOrder.ids[place] ?? ""
    property Item tile: null
    onTileIdChanged: take()
    Component.onCompleted: take()
    function take() {
        tile = tileId !== "" ? qp.tileObject(tileId) : null
        if (tile) tile.parent = holder
    }
    readonly property point shift: {
        const to = ts.qp.shownAt(place), a = ts.qp.dragPlaces[place], b = ts.qp.dragPlaces[to]
        return to !== place && a && b ? Qt.point(b.x - a.x, b.y - a.y) : Qt.point(0, 0)
    }
    Layout.fillWidth: true
    implicitHeight: tile ? tile.implicitHeight : 0
    z: ts.qp.dragId === tileId ? 1 : 0
    opacity: ts.qp.dragOn && ts.qp.dragId === tileId ? 0 : 1     // the ghost is it
    Item {
        id: holder
        width: ts.width; height: ts.height
        transform: Translate {
            x: ts.shift.x; y: ts.shift.y
            Behavior on x { enabled: ts.qp.dragSlide; NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
            Behavior on y { enabled: ts.qp.dragSlide; NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
        }
    }
    Binding { target: ts.tile; property: "width"; value: ts.width; when: ts.tile !== null && ts.tile.parent === holder; restoreMode: Binding.RestoreNone }
    Binding { target: ts.tile; property: "height"; value: ts.height; when: ts.tile !== null && ts.tile.parent === holder; restoreMode: Binding.RestoreNone }
    Connections {
        target: ts.tile
        function onDragBegin(p) { ts.qp.tileBegin(ts.tileId, p) }
        function onDragMove(p)  { ts.qp.tileMove(p) }
        function onDragEnd()    { ts.qp.tileEnd() }
        function onDragCancel() { ts.qp.tileCancel() }
    }
}
