// A Nerd Font icon (nf-md-*) for the status bar, given by its codepoint.
import QtQuick

Text {
    font.family: Theme.barFont
    font.pixelSize: Theme.barGlyph
    color: Theme.fg
    verticalAlignment: Text.AlignVCenter
}
