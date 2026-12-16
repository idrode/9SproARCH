// A calendar alarm ringing (Events.ringing): full screen over everything,
// the event's time big, its title, and two buttons: Posponer (5 min) and
// Detener. With the session locked the lock screen shows the same
// (nx769j-greeter --lock reads $XDG_RUNTIME_DIR/nx769j-alarm-ringing).
import Quickshell
import Quickshell.Wayland
import QtQuick

PanelWindow {
    id: root

    readonly property var ev: Events.ringing
    visible: ev !== null || fade.opacity > 0
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "nx769j-alarm"
    TouchLog { name: "nx769j-alarm" }   // press log (TouchLog.qml)
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    property string title: ""
    property string time: ""
    onEvChanged: if (ev) { title = ev.title; time = Qt.formatDateTime(new Date(ev.at), "HH:mm") }

    Rectangle {
        id: fade
        anchors.fill: parent
        color: Theme.pick("#000000", Theme.cyan)
        opacity: root.ev ? 0.94 : 0
        Behavior on opacity { NumberAnimation { duration: Theme.animNormal } }
        MouseArea { anchors.fill: parent }      // nothing below gets the touches
    }

    Column {
        anchors.centerIn: parent
        anchors.verticalCenterOffset: -60
        spacing: 10
        opacity: fade.opacity / 0.94

        Icon {
            anchors.horizontalCenter: parent.horizontalCenter
            text: "alarm"
            font.pixelSize: 56
            color: Theme.edge(Theme.qsMint)
            SequentialAnimation on scale {        // a little shake while ringing
                running: root.ev !== null
                loops: Animation.Infinite
                NumberAnimation { to: 1.12; duration: 260; easing.type: Easing.OutQuad }
                NumberAnimation { to: 1.0; duration: 260; easing.type: Easing.InQuad }
                PauseAnimation { duration: 500 }
            }
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.time
            color: Theme.fg
            font { family: Theme.barFont; pixelSize: 84; weight: Font.Light }
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            width: root.width - 64
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            text: root.title
            color: Theme.fg
            font { family: Theme.barFont; pixelSize: 24 }
        }
    }

    Row {
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 120 }
        spacing: 18
        opacity: fade.opacity / 0.94
        Repeater {
            model: [{ t: "Posponer " + Events.snoozeMinutes + " min", k: "snooze" },
                    { t: "Detener", k: "stop" }]
            Rectangle {
                required property var modelData
                width: 200; height: 68; radius: Theme.r(34)
                color: modelData.k === "stop" ? Theme.pick(Theme.qsMint, Theme.mint) : Theme.pick("#242827", "#ffffff")
                border { width: Theme.line(0); color: Theme.ink }
                HardShadow { off: 6 }
                scale: tap.pressed ? 0.95 : 1
                Behavior on scale { NumberAnimation { duration: Theme.animFast } }
                Text {
                    anchors.centerIn: parent
                    text: parent.modelData.t
                    color: parent.modelData.k === "stop" ? Theme.qsMintInk : Theme.fg
                    font { family: Theme.barFont; pixelSize: 19; bold: true }
                }
                TapHandler {
                    id: tap
                    onTapped: parent.modelData.k === "stop" ? Events.stop() : Events.snooze()
                }
            }
        }
    }
}
