// A Material Symbols icon by its ligature name ("call").
import QtQuick

Text {
    property bool filled: false
    font.family: Theme.icons
    font.pixelSize: 24
    font.variableAxes: { "FILL": filled ? 1 : 0, "wght": 400, "opsz": 24 }
    color: Theme.fg
    renderType: Text.NativeRendering     // the default one leaves holes in filled icons
    horizontalAlignment: Text.AlignHCenter
    verticalAlignment: Text.AlignVCenter
}
