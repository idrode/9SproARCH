// The island's system view, like the laptop island's SysInfo pill (its
// SysHtopView + SysMiniGraphs): on the left the CPU (top) and memory
// (bottom) history graphs; on the right, monospaced like htop's header, a
// bar per core and the total, memory and swap, tasks and load, uptime and
// the three processes using most CPU. Colours by threshold; the labels
// (CPU, Mem, Swp...) in mint.
import QtQuick

Row {
    id: view

    required property var sysState      // SysInfo.qml
    property real viewWidth:  480
    property real viewHeight: 110
    spacing: 14

    readonly property color labelColor: Theme.qsMint
    readonly property color valueColor: Theme.fg
    readonly property color dimColor:   "#888888"
    readonly property int   fontSize:   14
    readonly property var   st: sysState

    // CPU above, memory below
    Column {
        id: graphs
        anchors.verticalCenter: parent.verticalCenter
        spacing: 8
        readonly property real gw: 150
        readonly property real gh: (view.viewHeight - spacing) / 2
        MiniGraph {
            width: graphs.gw; height: graphs.gh
            values: view.st ? view.st.cpuHistory : []
            readonly property real v: view.st ? view.st.cpuPercent : 0
            lineColor: Theme.cpuLine(v)
            fillColor: Theme.cpuFill(v)
        }
        MiniGraph {
            width: graphs.gw; height: graphs.gh
            values: view.st ? view.st.ramHistory : []
            readonly property real v: view.st ? view.st.ramPercent : 0
            lineColor: Theme.memLine(v)
            fillColor: Theme.memFill(v)
        }
    }

    Column {
        id: info
        anchors.verticalCenter: parent.verticalCenter
        width: view.viewWidth - graphs.width - view.spacing
        spacing: 3

        // CPU: a vertical bar per core, then the total
        Row {
            spacing: 8
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "CPU"
                color: view.labelColor
                font { pixelSize: view.fontSize; family: Theme.barFont; bold: true }
            }
            Row {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 3
                Repeater {
                    model: view.st ? view.st.coreUsage : []
                    Rectangle {
                        required property var modelData
                        width: 8; height: 16; radius: 2
                        color: Theme.qsHairline
                        Rectangle {
                            anchors.bottom: parent.bottom
                            width: parent.width
                            height: Math.max(1, parent.height * modelData / 100)
                            radius: 2
                            color: Theme.cpuLine(modelData)
                            Behavior on height { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }
                        }
                    }
                }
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
                + ", <font color='#a3e635'>" + view.st.tasksRunning + " run</font>"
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
}
