// A card of the quick settings (QuickPanel.qml), in the style of the
// laptop island's M3Card: grey-green, rounded, soft shadow, an optional
// spaced uppercase title, and an entrance (fade + small drop, OutCubic)
// each time its stage appears, delayed by `order` so the cards come in one
// after another.
import QtQuick
import QtQuick.Effects
import QtQuick.Layouts

Rectangle {
    id: card
    default property alias content: inner.data
    property string title: ""
    property bool shownIn: true
    property int order: 0
    property int padding: 0     // the cards are black now: no inner margin, even gaps

    Layout.fillWidth: true
    implicitHeight: inner.implicitHeight + padding * 2
    radius: Theme.qsCardRadius
    color: Theme.qsCard

    RectangularShadow {
        anchors.fill: parent
        z: -1
        radius: card.radius
        blur: 14
        offset: Qt.vector2d(0, 3)
        color: Theme.qsShadow
        cached: true
    }

    ColumnLayout {
        id: inner
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: card.padding }
        spacing: 10
        Text {
            visible: card.title !== ""
            Layout.leftMargin: 4
            text: card.title
            color: Theme.qsInkVariant
            font { family: Theme.barFont; pixelSize: 11; weight: Font.Medium
                   letterSpacing: 1.4; capitalization: Font.AllUppercase }
        }
    }

    // entrance: no binding on opacity / the shift, the animations own them
    opacity: 0
    transform: Translate { id: shift; y: 10 }
    Component.onCompleted: if (shownIn) { opacity = 1; shift.y = 0 }
    onShownInChanged: {
        if (shownIn) { leave.stop(); enter.restart() }
        else { enter.stop(); leave.restart() }
    }
    SequentialAnimation {
        id: enter
        PropertyAction { target: card; property: "opacity"; value: 0 }
        PropertyAction { target: shift; property: "y"; value: 10 }
        PauseAnimation { duration: 70 + card.order * 55 }
        ParallelAnimation {
            NumberAnimation { target: card;  property: "opacity"; to: 1; duration: 220; easing.type: Easing.OutCubic }
            NumberAnimation { target: shift; property: "y";       to: 0; duration: 280; easing.type: Easing.OutCubic }
        }
    }
    NumberAnimation { id: leave; target: card; property: "opacity"; to: 0
                      duration: 140; easing.type: Easing.InCubic }
}
