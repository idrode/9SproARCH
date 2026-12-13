// Right side of the status bar: Tailscale, Bluetooth, wifi, mobile network,
// battery.
// Used by the bar (StatusBar.qml) and, in the same place, by the quick
// settings while they cover it (QuickPanel.qml).
import QtQuick
import QtQuick.Layouts

RowLayout {
    id: icons
    property real numberK: 0    // 0..1: the battery shows its percentage inside
    spacing: 6

    // Tailscale (if installed): the nine dots, dimmed while it is down.
    TailscaleIcon {
        visible: Status.tailscaleInstalled
        dot: 4.5; gap: 2
        color: Theme.fg
        connecting: Status.tailscaleConnecting
        opacity: Status.tailscaleUp || Status.tailscaleConnecting ? 1 : 0.4
        Layout.alignment: Qt.AlignVCenter
    }

    BarGlyph {
        visible: Status.btOn
        text: Status.btDevice ? "\u{F00B1}" : "\u{F00AF}"   // bluetooth_connect / bluetooth
    }

    WifiIcon {
        visible: Status.wifi !== null
        implicitWidth: Theme.barGlyph; implicitHeight: Theme.barGlyph
        powered: Status.wifiPowered
        bars: Status.wifiBars()
        color: Theme.fg
    }

    // Mobile network: generation label before the bars, R when roaming.
    // Mobile data switch off (still on the network for calls and SMS, but
    // no data): only the bars, dimmed, no generation label or R.
    Row {
        id: cellRow
        spacing: 2
        readonly property bool dataOff: Status.dataSwitch && !Status.dataOn
        opacity: dataOff ? 0.4 : 1
        BarText {
            visible: !cellRow.dataOff && Status.cell && Status.cell.tech !== ""
            text: Status.cell ? Status.cell.tech : ""
            font.pixelSize: Theme.barFontSize - 4
            font.weight: Font.Bold
            anchors.verticalCenter: parent.verticalCenter
        }
        CellIcon {
            width: Theme.barGlyph; height: Theme.barGlyph
            powered: Status.cellOn
            bars: Status.cellBars()
            color: Theme.fg
            anchors.verticalCenter: parent.verticalCenter
        }
        BarText {
            visible: !cellRow.dataOff && Status.cell && Status.cell.roaming
            text: "R"
            font.pixelSize: Theme.barFontSize - 5
            font.weight: Font.Bold
            anchors.verticalCenter: parent.verticalCenter
        }
    }

    BatteryGlyph { scale_: 1.15; numberK: icons.numberK; Layout.leftMargin: 2 }
    BarGlyph {
        visible: Status.charging
        text: "\u{F140B}"                                   // lightning_bolt
        font.pixelSize: Theme.barGlyph - 3
        Layout.leftMargin: -5
    }
}
