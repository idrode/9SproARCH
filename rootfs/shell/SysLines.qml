// The island's system view in the "negro" theme (SysHtopView.qml holds it):
// text only as there, in thin lines: three big figures, a row of facts and
// the processes using most CPU. A file of its own: a hot reload does not find
// `component`s added to a file that had none.
import QtQuick

Column {
    id: lines
    required property var view          // SysHtopView.qml
    width: view.viewWidth
    spacing: 16

    component Cap: Text {
        color: Theme.sky
        font { family: Theme.font; pixelSize: 11; weight: Font.Medium; capitalization: Font.AllUppercase; letterSpacing: 2 }
    }
    component Figure: Column {
        id: fig
        property string cap
        property string value
        property string unit
        property string under
        property color ink: Theme.tone("#ffffff")
        width: (lines.view.viewWidth - 2) / 3
        spacing: 2
        Cap { anchors.horizontalCenter: parent.horizontalCenter; text: fig.cap }
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 4
            Text { id: big; text: fig.value; color: fig.ink; font { family: Theme.font; pixelSize: 50; weight: Font.Thin } }
            Text { anchors.baseline: big.baseline; text: fig.unit; color: Theme.orange; font { family: Theme.font; pixelSize: 16; weight: Font.Light } }
        }
        Text { anchors.horizontalCenter: parent.horizontalCenter; text: fig.under; color: Theme.qsMuted; font { family: Theme.font; pixelSize: 12 } }
    }
    component Hairline: Rectangle { width: 1; height: 56; anchors.verticalCenter: parent.verticalCenter; color: Theme.hair }
    function gb(mb) { return (mb / 1024).toFixed(1).replace(".", ",") }

    Cap { text: "Sistema"; color: Theme.tone("#ffffff"); leftPadding: 4; font { pixelSize: 17; weight: Font.Normal; letterSpacing: 3 } }
    Row {
        Figure { cap: "CPU"; value: lines.view.st ? Math.round(lines.view.st.cpuPercent) : ""; unit: "%"
                 ink: Theme.cpuLine(lines.view.st ? lines.view.st.cpuPercent : 0); under: lines.view.st && lines.view.st.coreUsage.length ? lines.view.st.coreUsage.length + " núcleos" : "" }
        Hairline {}
        Figure { cap: "Memoria"; value: lines.view.st ? lines.gb(lines.view.st.ramUsedMB) : ""; unit: "GB"
                 ink: Theme.memLine(lines.view.st ? lines.view.st.ramPercent : 0); under: lines.view.st ? "de " + lines.gb(lines.view.st.totalRamMB) : "" }
        Hairline {}
        Figure { cap: "Swap"; value: lines.view.st ? lines.gb(lines.view.st.swapUsedMB) : ""; unit: "GB"
                 under: !lines.view.st ? "" : lines.view.st.swapTotalMB > 0 ? "de " + lines.gb(lines.view.st.swapTotalMB) : "sin swap" }
    }
    Rectangle {
        width: parent.width; height: 64; radius: Theme.r(24)
        color: "transparent"
        border { width: 1; color: Theme.hair }
        Row {
            anchors.centerIn: parent
            Repeater {
                model: lines.view.st ? [["Tareas", lines.view.st.tasksTotal + " · " + lines.view.st.tasksRunning + (lines.view.st.tasksRunning === 1 ? " activa" : " activas")], ["Carga", lines.view.st.loadAvg.replace(/\./g, ",")], ["Encendido", lines.view.st.uptimeText]] : []
                Column {
                    required property var modelData
                    width: (lines.view.viewWidth - 24) / 3
                    spacing: 4
                    Cap { anchors.horizontalCenter: parent.horizontalCenter; text: modelData[0]; font.pixelSize: 10 }
                    Text { anchors.horizontalCenter: parent.horizontalCenter; text: modelData[1]; color: Theme.tone("#ffffff"); font { family: Theme.font; pixelSize: 15 } }
                }
            }
        }
    }
    Row {       // the processes using most CPU
        spacing: 8
        Repeater {
            model: 3
            Rectangle {
                required property int index
                readonly property var proc: lines.view.st && lines.view.st.topProcs[index] || null
                width: (lines.view.viewWidth - 16) / 3; height: 40; radius: Theme.r(20)
                color: "transparent"
                border { width: 1; color: Theme.hair }
                Text {
                    anchors { left: parent.left; leftMargin: 14; right: pct.left; rightMargin: 6; verticalCenter: parent.verticalCenter }
                    text: parent.proc ? parent.proc.name : ""; elide: Text.ElideRight; textFormat: Text.PlainText
                    color: Theme.tone("#ffffff"); font { family: Theme.font; pixelSize: 13 }
                }
                Text {
                    id: pct
                    anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                    text: parent.proc ? Math.round(parent.proc.cpu) + "%" : ""
                    color: parent.proc && parent.proc.cpu > 80 ? Theme.orange : Theme.sky; font { family: Theme.font; pixelSize: 13 }
                }
            }
        }
    }
}
