// Recent apps, Android style: a row of cards, one per open window, with a
// snapshot of it. Tap a card to go to it, swipe it up to close it, tap the
// empty space to go back. Opened by the bottom gesture (Gestures.qml).
import Quickshell
import Quickshell.Wayland
import QtQuick
import QtQuick.Layouts

PanelWindow {
    id: root

    property bool shown: false
    function open()  { shown = true }
    function close() { shown = false }

    visible: shown
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "nx769j-recents"
    TouchLog { name: "nx769j-recents" }   // press log (TouchLog.qml)
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    Rectangle {
        anchors.fill: parent
        color: Theme.pick("#000000", Theme.recentsBack)
        opacity: Theme.pick(0.88, 1)
        TapHandler { onTapped: root.close() }
    }

    // Built when shown, so every opening takes fresh snapshots.
    Loader {
        anchors.fill: parent
        active: root.shown
        sourceComponent: Item {
            id: page
            readonly property var apps: ToplevelManager.toplevels.values

            Label {
                anchors.centerIn: parent
                visible: page.apps.length === 0
                text: "No hay apps abiertas"
                color: Theme.fgDim
                font.pixelSize: 17
            }

            ListView {
                id: list
                anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter
                          verticalCenterOffset: -20 }
                height: parent.height * 0.68
                orientation: ListView.Horizontal
                spacing: 18
                model: page.apps
                snapMode: ListView.SnapToItem
                highlightRangeMode: ListView.StrictlyEnforceRange
                preferredHighlightBegin: (width - cardWidth) / 2
                preferredHighlightEnd: (width + cardWidth) / 2
                readonly property real cardWidth: width * 0.70
                Component.onCompleted: {
                    // Start on the app that was in use.
                    for (let i = 0; i < page.apps.length; i++)
                        if (page.apps[i].activated) { currentIndex = i; positionViewAtIndex(i, ListView.Center) }
                }

                delegate: Item {
                    id: slot
                    required property var modelData
                    width: list.cardWidth
                    height: list.height

                    Item {
                        id: card
                        width: parent.width
                        height: parent.height
                        opacity: 1 - Math.min(1, Math.max(0, -y) / 300)

                        Behavior on y { enabled: !swipe.active; NumberAnimation { duration: Theme.animNormal; easing.type: Easing.OutCubic } }

                        Text {
                            id: title
                            anchors { left: parent.left; right: parent.right; top: parent.top }
                            text: slot.modelData.title || slot.modelData.appId
                            color: Theme.fg
                            font.family: Theme.font
                            font.pixelSize: 15
                            elide: Text.ElideRight
                            horizontalAlignment: Text.AlignHCenter
                        }

                        Rectangle {
                            anchors { left: parent.left; right: parent.right; top: title.bottom; topMargin: 8; bottom: parent.bottom }
                            radius: Theme.r(20)
                            color: Theme.tile
                            clip: !Theme.neo
                            HardShadow { off: 6 }
                            border { width: Theme.line(0); color: Theme.ink }
                            ScreencopyView {
                                anchors.fill: parent
                                anchors.margins: Theme.line(1)
                                captureSource: slot.modelData
                                live: false
                            }
                        }

                        TapHandler {
                            onTapped: { slot.modelData.activate(); root.close() }
                        }
                        DragHandler {
                            id: swipe
                            target: card
                            xAxis.enabled: false
                            yAxis.maximum: 0
                            onActiveChanged: {
                                if (active) return
                                if (card.y < -card.height / 4) {
                                    slot.modelData.close()
                                    card.y = -card.height - 40
                                } else {
                                    card.y = 0
                                }
                            }
                        }
                    }
                }
            }

            // Close everything.
            Rectangle {
                visible: page.apps.length > 1
                anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom
                          bottomMargin: Theme.navHeight + 28 }
                width: 150; height: 40; radius: Theme.r(20)
                color: Theme.tile
                border { width: Theme.line(0); color: Theme.ink }
                HardShadow { off: 4 }
                Label { anchors.centerIn: parent; text: "Cerrar todo"; font.pixelSize: 15 }
                TapHandler {
                    onTapped: {
                        const all = page.apps.slice()
                        for (const t of all) t.close()
                        root.close()
                    }
                }
            }
        }
    }
}
