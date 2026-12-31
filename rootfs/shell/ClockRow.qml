// What the clock's pill holds: the time and, with the screen kept on, the cup.
// Used by the bar (StatusBar.qml) and by the calendar as it opens (ClockCard.qml).
import QtQuick

Row {
    spacing: 6
    BarText {
        anchors.verticalCenter: parent.verticalCenter
        text: Qt.formatDateTime(Status.now, "HH:mm")
    }
    BarGlyph {
        visible: KeepAwake.on                               // quick settings: the screen never turns off alone
        anchors.verticalCenter: parent.verticalCenter
        text: "\u{F0176}"                                   // coffee
    }
}
