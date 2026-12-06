// A Material Symbols icon, given by its ligature name ("bluetooth").
import QtQuick

Text {
    property bool filled: true
    font.family: Theme.icons
    font.pixelSize: Theme.barIcon
    font.variableAxes: { "FILL": filled ? 1 : 0, "wght": 500, "opsz": 20 }
    color: Theme.fg
    verticalAlignment: Text.AlignVCenter
    horizontalAlignment: Text.AlignHCenter
}
