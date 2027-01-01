// A new notification (Notifs.latest): a black card that springs out of the
// island for a few seconds, like the island's own card. Tap = open (the
// default action: an Android app opens), drag up = hide (it stays in the
// list). Calls do not come here (CallRinger.qml).
import Quickshell
import Quickshell.Wayland
import QtQuick

PanelWindow {
    id: root

    property var n: null
    property bool shown: false
    property real p: 0              // 0 hidden .. 1 shown (spring overshoots)
    property real dragY: 0

    visible: p > 0.01 || shown
    anchors { top: true; left: true; right: true }
    implicitHeight: 200
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "nx769j-notif-banner"
    TouchLog { name: "nx769j-notif-banner" }   // press log (TouchLog.qml)
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    mask: Region { item: hitArea }

    Connections {
        target: Notifs
        function onBannerSerialChanged() {
            if (!Notifs.latest) return
            root.n = Notifs.latest
            root.dragY = 0
            root.show()
        }
        function onLatestChanged() { if (!Notifs.latest && root.n !== null && root.shown) root.hide() }
    }

    function show() {
        shown = true
        closeAnim.stop()
        openAnim.from = p
        openAnim.restart()
        hideTimer.restart()
    }
    function hide() {
        if (!shown) return
        shown = false
        openAnim.stop()
        closeAnim.from = p
        closeAnim.restart()
        hideTimer.stop()
    }
    Timer { id: hideTimer; interval: 5000; onTriggered: root.hide() }

    SpringAnimation { id: openAnim; target: root; property: "p"; to: 1; spring: 3.2; damping: 0.3; epsilon: 0.005 }
    NumberAnimation { id: closeAnim; target: root; property: "p"; to: 0; duration: 220; easing.type: Easing.OutCubic }

    // untransformed copy of the card's rect: the input region
    Item {
        id: hitArea
        x: card.x; y: card.y; width: card.width; height: card.height
        visible: root.shown
    }

    Rectangle {
        id: card
        x: 10
        y: Theme.barTop + Math.min(0, root.dragY)
        width: root.width - 20
        height: Math.max(84, content.implicitHeight + 28)
        radius: Theme.r(30)
        color: Theme.pick("#000000", Theme.qsPanel)
        border { width: Theme.side ? 1 : Theme.line(0); color: Theme.sd(Theme.sLine, Theme.ink) }
        HardShadow { off: 5 }
        opacity: Math.min(1, root.p * 2.5)
        transform: Scale {
            origin.x: card.width / 2
            origin.y: 0
            xScale: 0.35 + 0.65 * root.p
            yScale: 0.55 + 0.45 * root.p
        }

        Row {
            id: content
            anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter
                      leftMargin: 16; rightMargin: 18 }
            spacing: 14
            opacity: Math.max(0, (root.p - 0.35) / 0.65)

            Image {
                id: icon
                width: 44; height: 44
                anchors.verticalCenter: parent.verticalCenter
                source: Notifs.iconOf(root.n)
                sourceSize { width: 88; height: 88 }
                fillMode: Image.PreserveAspectFit
                smooth: true
                visible: status === Image.Ready
            }
            Column {
                width: content.width - (icon.visible ? icon.width + content.spacing : 0)
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2
                Text {
                    width: parent.width
                    text: root.n ? (root.n.appName || "") : ""
                    color: Theme.fgDim
                    elide: Text.ElideRight
                    font { family: Theme.barFont; pixelSize: 13 }
                    visible: text !== ""
                }
                Text {
                    width: parent.width
                    text: root.n ? (root.n.summary || "") : ""
                    color: Theme.fg
                    elide: Text.ElideRight
                    font { family: Theme.barFont; pixelSize: 17; bold: true }
                }
                Text {
                    width: parent.width
                    text: root.n ? (root.n.body || "") : ""
                    color: Theme.fg
                    wrapMode: Text.Wrap
                    maximumLineCount: 3
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                    font { family: Theme.barFont; pixelSize: 15 }
                    visible: text !== ""
                }
            }
        }

        TapHandler {
            onTapped: {
                const n = root.n
                root.hide()
                Notifs.open(n)
            }
        }
        DragHandler {
            target: null
            yAxis.enabled: true
            xAxis.enabled: false
            onActiveChanged: {
                if (active) { hideTimer.stop(); return }
                if (root.dragY < -30) root.hide()
                else { root.dragY = 0; hideTimer.restart() }
            }
            onTranslationChanged: root.dragY = translation.y
        }
    }
}
