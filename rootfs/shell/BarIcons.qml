// Right side of the status bar (the keep-awake cup is by the clock): Tor and Tailscale (only while up), silence, Bluetooth, mobile
// network, wifi, battery.
// Used by the bar (StatusBar.qml) and, in the same place, by the quick
// settings while they cover it (QuickPanel.qml).
import QtQuick
import QtQuick.Layouts

RowLayout {
    id: icons
    property real numberK: 0    // 0..1: the battery shows its percentage inside
    spacing: 6

    // Tor (Tor.qml): only while it is on or connecting, its rings waving.
    TorIcon {
        visible: Tor.on || Tor.connecting
        implicitWidth: Theme.barGlyph + 1; implicitHeight: Theme.barGlyph + 1
        connecting: Tor.connecting; on: Tor.on
        color: Theme.fg
        Layout.alignment: Qt.AlignVCenter
    }

    // Tailscale: the nine dots, only while it is up or connecting.
    TailscaleIcon {
        visible: Status.tailscaleInstalled && (Status.tailscaleUp || Status.tailscaleConnecting)
        dot: 4.5; gap: 2
        color: Theme.fg
        connecting: Status.tailscaleConnecting
        Layout.alignment: Qt.AlignVCenter
    }

    Rectangle {                                             // the screen is being recorded
        visible: Recorder.active
        implicitWidth: 12; implicitHeight: 12; radius: 6
        color: Theme.accent
        Layout.alignment: Qt.AlignVCenter
    }

    BarGlyph {
        visible: Silence.on                                 // side switch: calls and notifications without sound
        text: "\u{F009B}"                                   // bell_off
    }

    BarGlyph {
        visible: Status.btOn
        text: Status.btDevice ? "\u{F00B1}" : "\u{F00AF}"   // bluetooth_connect / bluetooth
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

    WifiIcon {
        visible: Status.wifi !== null
        implicitWidth: Theme.barGlyph; implicitHeight: Theme.barGlyph
        powered: Status.wifiPowered
        bars: Status.wifiBars()
        color: Theme.fg
    }

    BatteryGlyph { scale_: 1.15; numberK: icons.numberK; Layout.leftMargin: 2 }
    BarGlyph {
        visible: Status.charging
        text: "\u{F140B}"                                   // lightning_bolt
        font.pixelSize: Theme.barGlyph - 3
        Layout.leftMargin: -5
    }
}
