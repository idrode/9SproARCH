// Android-style status bar: clock on the left; Bluetooth, wifi, mobile
// network and battery on the right. Reserves its height so windows start
// below it, and stays when an app goes fullscreen. Text and glyphs in
// kitty's font (CaskaydiaCove Nerd Font, Material Design icons).
// The island (Island.qml) sits over its centre; a pull down on its right
// part opens the quick settings (QuickPanel.qml).
import Quickshell
import Quickshell.Wayland
import QtQuick
import QtQuick.Layouts

PanelWindow {
    id: bar

    anchors { top: true; left: true; right: true }
    implicitHeight: Theme.barHeight
    // Status.barHidden (two fingers up twice): gone, windows take its room
    // animated with the island (Status.barZoneP): the window follows it
    exclusiveZone: Math.round(Theme.barHeight * Status.barZoneP)
    // stays mapped while its contents fade out with the island
    visible: !Status.barHidden || Status.barFade > 0 || Status.barZoneP > 0
    color: "transparent"     // just the text over the wallpaper / apps
    WlrLayershell.namespace: "nx769j-statusbar"

    // Nerd Font (nf-md-*) glyphs.
    function wifiGlyph() {
        if (!Status.wifiPowered) return "\u{F05AA}"     // wifi_off
        const w = Status.wifi
        if (!w) return "\u{F092F}"                      // wifi_strength_outline
        if (w.dbm >= -55) return "\u{F0928}"            // wifi_strength_4
        if (w.dbm >= -67) return "\u{F0925}"            // 3
        if (w.dbm >= -75) return "\u{F0922}"            // 2
        return "\u{F091F}"                              // 1
    }
    function cellGlyph() {
        const c = Status.cell
        if (!c || c.state === "disabled" || c.state === "failed") return "\u{F0783}"  // signal_off
        if (c.quality >= 60) return "\u{F08BE}"         // signal_cellular_3
        if (c.quality >= 30) return "\u{F08BD}"         // 2
        if (c.quality > 0)   return "\u{F08BC}"         // 1
        return "\u{F08BF}"                              // outline
    }

    BarText {
        // with the quick settings coming down, their flying clock takes over
        opacity: Status.quickPanel > 0 ? 0 : Status.barOpacity * Status.barFade
        anchors { left: parent.left; leftMargin: Theme.barPad
                  verticalCenter: parent.verticalCenter; verticalCenterOffset: Theme.barTop / 2 }
        text: Qt.formatDateTime(Status.now, "HH:mm")
    }

    RowLayout {
        opacity: Status.barOpacity * Status.barFade
        anchors { right: parent.right; rightMargin: Theme.barPad
                  verticalCenter: parent.verticalCenter; verticalCenterOffset: Theme.barTop / 2 }
        spacing: 6

        BarGlyph {
            visible: Status.btOn
            text: Status.btDevice ? "\u{F00B1}" : "\u{F00AF}"   // bluetooth_connect / bluetooth
        }

        BarGlyph {
            visible: Status.wifi !== null
            text: bar.wifiGlyph()
        }

        // Mobile network: generation label before the bars, R when roaming.
        Row {
            spacing: 1
            BarText {
                visible: Status.cell && Status.cell.tech !== ""
                text: Status.cell ? Status.cell.tech : ""
                font.pixelSize: Theme.barFontSize - 4
                font.weight: Font.Bold
                anchors.verticalCenter: parent.verticalCenter
            }
            BarGlyph { text: bar.cellGlyph(); anchors.verticalCenter: parent.verticalCenter }
            BarText {
                visible: Status.cell && Status.cell.roaming
                text: "R"
                font.pixelSize: Theme.barFontSize - 5
                font.weight: Font.Bold
                anchors.verticalCenter: parent.verticalCenter
            }
        }

        BatteryGlyph { scale_: 1.15; Layout.leftMargin: 2 }
        BarGlyph {
            visible: Status.charging
            text: "\u{F140B}"                                   // lightning_bolt
            font.pixelSize: Theme.barGlyph - 3
            Layout.leftMargin: -5
        }
    }
}
