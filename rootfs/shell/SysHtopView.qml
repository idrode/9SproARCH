// The island's system view, like the laptop island's SysInfo pill (its
// SysHtopView), text only (no graphs or core bars, user request):
// monospaced like htop's header, the total CPU, memory and swap, tasks and
// load, uptime and the three processes using most CPU. Colours by threshold; the labels
// (CPU, Mem, Swp...) in mint. "negro" says the same in thin
// lines (SysLines.qml).
import QtQuick

Row {
    id: view
    readonly property var htop: view

    required property var sysState      // SysInfo.qml
    property real viewWidth:  480
    property real viewHeight: 110
    spacing: 14

    readonly property color labelColor: Theme.qsMintText
    readonly property color valueColor: Theme.fg
    readonly property color dimColor:   Theme.qsMuted
    readonly property int   fontSize:   14
    readonly property var   st: sysState

    Column {
        id: info
        visible: !Theme.mango
        anchors.verticalCenter: parent.verticalCenter
        width: view.viewWidth
        spacing: 3

        // CPU total
        Row {
            spacing: 8
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "CPU"
                color: view.labelColor
                font { pixelSize: view.fontSize; family: Theme.barFont; bold: true }
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: view.st ? Math.round(view.st.cpuPercent) + "%" : ""
                color: view.st ? Theme.cpuLine(view.st.cpuPercent) : view.valueColor
                font { pixelSize: view.fontSize; family: Theme.barFont; bold: true }
            }
        }

        // Mem and Swp
        Text {
            width: info.width
            elide: Text.ElideRight
            textFormat: Text.StyledText
            font { pixelSize: view.fontSize; family: Theme.barFont }
            color: view.valueColor
            text: !view.st ? "" :
                  "<font color='" + view.labelColor + "'><b>Mem</b></font> "
                + "<font color='" + Theme.memLine(view.st.ramPercent) + "'>" + view.st.fmtGB(view.st.ramUsedMB) + "</font>"
                + "/" + view.st.fmtGB(view.st.totalRamMB)
                + "  <font color='" + view.labelColor + "'><b>Swp</b></font> "
                + view.st.fmtGB(view.st.swapUsedMB) + "/" + view.st.fmtGB(view.st.swapTotalMB)
        }

        // Tasks and load
        Text {
            width: info.width
            elide: Text.ElideRight
            textFormat: Text.StyledText
            font { pixelSize: view.fontSize; family: Theme.barFont }
            color: view.valueColor
            text: !view.st ? "" :
                  "<font color='" + view.labelColor + "'><b>Tasks</b></font> " + view.st.tasksTotal
                + ", <font color='" + Theme.pick("#a3e635", Theme.neoOrangeText) + "'>" + view.st.tasksRunning + " run</font>"
                + "  <font color='" + view.labelColor + "'><b>Load</b></font> " + view.st.loadAvg
        }

        // Uptime
        Text {
            width: info.width
            elide: Text.ElideRight
            textFormat: Text.StyledText
            font { pixelSize: view.fontSize; family: Theme.barFont }
            color: view.valueColor
            text: !view.st ? "" :
                  "<font color='" + view.labelColor + "'><b>Uptime</b></font> " + view.st.uptimeText
        }

        // The processes using most CPU
        Text {
            width: info.width
            elide: Text.ElideRight
            textFormat: Text.StyledText
            font { pixelSize: view.fontSize; family: Theme.barFont }
            color: view.dimColor
            text: !view.st ? "" : view.st.topProcs.slice(0, 3).map(p =>
                  "<font color='" + view.valueColor + "'>" + p.name + "</font> "
                + "<font color='" + Theme.cpuLine(p.cpu) + "'>" + Math.round(p.cpu) + "%</font>").join("  ")
        }
    }

    SysLines { view: htop; visible: Theme.mango }
}
