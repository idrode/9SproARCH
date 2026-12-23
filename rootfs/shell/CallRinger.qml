// An incoming call (Notifs.call, from any app: Telegram on Android through
// nx769j-notif-bridge): full screen over everything, like AlarmRinger.qml.
// The app's icon, who calls, and two buttons: Silenciar (stops the ringtone,
// hides this; the call keeps ringing in the app) and Contestar (opens the
// app's call screen). With the session locked the lock screen shows a card
// instead (nx769j-greeter --lock reads $XDG_RUNTIME_DIR/nx769j-call-ringing).
import Quickshell
import Quickshell.Wayland
import QtQuick

PanelWindow {
    id: root

    readonly property var call: Notifs.call
    readonly property bool active: call !== null && !Notifs.silenced
    visible: active || fade.opacity > 0
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "nx769j-call"
    TouchLog { name: "nx769j-call" }   // press log (TouchLog.qml)
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    property string who: ""
    property string app: ""
    property string iconSrc: ""
    property bool canReject: false      // the phone's own calls (apps/telefono)
    onCallChanged: if (call) { canReject = Notifs.action(call, "reject") !== null; who = call.summary || ""; app = call.appName || ""; iconSrc = Notifs.iconOf(call) }

    Rectangle {
        id: fade
        anchors.fill: parent
        color: Theme.pick("#000000", Theme.white)
        opacity: root.active ? 0.96 : 0
        Behavior on opacity { NumberAnimation { duration: Theme.animNormal } }
        MouseArea { anchors.fill: parent }      // nothing below gets the touches
    }

    Column {
        anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 170 }
        spacing: 14
        opacity: fade.opacity / 0.96

        Image {
            anchors.horizontalCenter: parent.horizontalCenter
            width: 96; height: 96
            source: root.iconSrc
            sourceSize { width: 192; height: 192 }
            fillMode: Image.PreserveAspectFit
            visible: status === Image.Ready
            SequentialAnimation on scale {        // a soft pulse while ringing
                running: root.active
                loops: Animation.Infinite
                NumberAnimation { to: 1.08; duration: 500; easing.type: Easing.InOutSine }
                NumberAnimation { to: 1.0; duration: 500; easing.type: Easing.InOutSine }
            }
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.canReject ? "Llamada entrante" : "Llamada de " + (root.app || "una app")
            color: Theme.fgDim
            font { family: Theme.barFont; pixelSize: 18 }
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            width: root.width - 64
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            text: root.who
            color: Theme.fg
            font { family: Theme.barFont; pixelSize: 40; weight: Font.Light }
        }
    }

    Row {
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 130 }
        spacing: root.canReject ? 56 : 90
        opacity: fade.opacity / 0.96
        Repeater {
            model: (root.canReject ? [{ t: "Rechazar", k: "reject", icon: "call_end", c: "#ff453a", ink: "#ffffff" }] : [])
                .concat([{ t: "Silenciar", k: "silence", icon: "notifications_off", c: Theme.qsRow, ink: Theme.qsRowInk },
                    { t: "Contestar", k: "answer", icon: "call", c: Theme.pick("#30d158", Theme.mint), ink: Theme.qsRowInk }])
            Column {
                required property var modelData
                spacing: 10
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 84; height: 84; radius: Theme.r(42)
                    color: parent.modelData.c
                    border { width: Theme.line(0); color: Theme.ink }
                    HardShadow { off: 6 }
                    scale: tap.pressed ? 0.92 : 1
                    Behavior on scale { NumberAnimation { duration: Theme.animFast } }
                    Icon {
                        anchors.centerIn: parent
                        text: parent.parent.modelData.icon
                        font.pixelSize: 38
                        color: parent.parent.modelData.ink
                    }
                    TapHandler {
                        id: tap
                        onTapped: parent.parent.modelData.k === "answer" ? Notifs.answer()
                                : parent.parent.modelData.k === "reject" ? Notifs.reject() : Notifs.silence()
                    }
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: parent.modelData.t
                    color: Theme.fg
                    font { family: Theme.barFont; pixelSize: 16 }
                }
            }
        }
    }
}
