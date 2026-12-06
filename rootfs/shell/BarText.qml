// Status bar text in kitty's font (CaskaydiaCove Nerd Font).
import QtQuick

Text {
    font.family: Theme.barFont
    font.pixelSize: Theme.barFontSize
    font.weight: Font.DemiBold
    color: Theme.fg
    verticalAlignment: Text.AlignVCenter
}
