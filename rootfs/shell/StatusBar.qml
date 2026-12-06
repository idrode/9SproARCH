// Android-style status bar: clock on the left; Bluetooth, wifi, mobile
// network and battery on the right. Reserves its height so windows start
// below it. The island (Island.qml) sits over its centre; a pull down on
// its right part opens the quick settings (QuickPanel.qml).
import Quickshell
import Quickshell.Wayland
import QtQuick
import QtQuick.Layouts

PanelWindow {
    id: bar

    anchors { top: true; left: true; right: true }
    implicitHeight: Theme.barHeight
    exclusiveZone: Theme.barHeight
    color: "transparent"     // just the text over the wallpaper / apps
    WlrLayershell.namespace: "nx769j-statusbar"
    visible: !Theme.appFullscreen

    Label {
        // with the quick settings coming down, their flying clock takes over
        opacity: Status.quickPanel > 0 ? 0 : Status.barOpacity
        anchors { left: parent.left; leftMargin: Theme.barPad; verticalCenter: parent.verticalCenter }
        text: Qt.formatDateTime(Status.now, "HH:mm")
    }

    RowLayout {
        opacity: Status.barOpacity
        anchors { right: parent.right; rightMargin: Theme.barPad; verticalCenter: parent.verticalCenter }
        spacing: 5

        Icon {
            visible: Status.btOn
            text: Status.btDevice ? "bluetooth_connected" : "bluetooth"
            font.pixelSize: Theme.barIcon - 2
        }

        Icon {
            visible: Status.wifi !== null
            text: Status.wifiIcon()
        }

        // Mobile network: generation label before the bars, R when roaming.
        Row {
            spacing: 1
            Label {
                visible: Status.cell && Status.cell.tech !== ""
                text: Status.cell ? Status.cell.tech : ""
                font.pixelSize: Theme.barText - 3
                font.weight: Font.Bold
                anchors.verticalCenter: parent.verticalCenter
            }
            Icon { text: Status.cellIcon() }
            Label {
                visible: Status.cell && Status.cell.roaming
                text: "R"
                font.pixelSize: Theme.barText - 4
                font.weight: Font.Bold
                anchors.verticalCenter: parent.verticalCenter
            }
        }

        BatteryGlyph { Layout.leftMargin: 2 }
        Icon {
            visible: Status.charging
            text: "bolt"
            font.pixelSize: Theme.barIcon - 3
            Layout.leftMargin: -4
        }
        Label { text: Status.batteryPct + "%" }
    }
}
