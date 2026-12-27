// The sound panel of the "tarjeta" theme (QuickPanelCard.qml): a card that
// takes the room the clock card gives up, with one upright fader for each
// kind of sound (Sounds.qml). The one under the finger gets a square frame.
import QtQuick
import QtQuick.Layouts

Item {
    id: sp

    property real side: 390      // the room it gets when open
    property real corner: 8
    readonly property real radius: corner     // for the focus ring

    property real t: 0
    property bool isOpen: false
    readonly property real e: Math.max(0, Math.min(1, t))
    visible: e > 0.001
    onIsOpenChanged: Sounds.panelOpen = isOpen

    function open()    { isOpen = true; anim.to = 1; anim.restart() }
    function close()   { if (!isOpen) return; isOpen = false; anim.to = 0; anim.restart() }
    function toggle()  { isOpen ? close() : open() }
    function dismiss() { isOpen = false; anim.stop(); t = 0 }
    NumberAnimation { id: anim; target: sp; property: "t"
                      duration: 420; easing.overshoot: 1.7
                      easing.type: sp.isOpen ? Easing.OutBack : Easing.InBack }

    Rectangle {
        anchors.fill: parent
        radius: sp.corner
        GlassEdge {}
        color: "#e6000000"
        border { width: 1; color: "transparent" }
        clip: sp.e < 0.98

        RowLayout {
            anchors.centerIn: parent
            width: sp.side - 24
            height: parent.height - 24
            opacity: Math.max(0, sp.e * 2 - 1)
            spacing: 6
            uniformCellSizes: true
            Repeater {
                model: [
                    { kind: "media", icon: "music_note",    name: "Multimedia" },
                    { kind: "call",  icon: "call",          name: "Llamadas" },
                    { kind: "ring",  icon: "ring_volume",   name: "Tono" },
                    { kind: "notif", icon: "notifications", name: "Avisos" },
                    { kind: "alarm", icon: "alarm",         name: "Alarma" },
                ]
                Rectangle {
                    id: fader
                    required property var modelData
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: 6
                    color: "transparent"
                    border { width: 1; color: drag.pressed ? Theme.qsAccent : "transparent" }

                    property real dragFrac: 0
                    readonly property real frac: drag.pressed ? dragFrac
                        : Math.max(0, Math.min(1, Sounds.level(modelData.kind)))

                    Text {
                        id: pct
                        anchors { top: parent.top; topMargin: 10; horizontalCenter: parent.horizontalCenter }
                        text: Math.round(fader.frac * 100)
                        color: Theme.qsInk
                        font { family: Theme.font; pixelSize: 15 }
                    }
                    Rectangle {
                        id: track
                        anchors { top: pct.bottom; topMargin: 8; bottom: label.top; bottomMargin: 8
                                  horizontalCenter: parent.horizontalCenter }
                        width: Math.min(parent.width - 6, 58)
                        radius: 18
                        color: Theme.qsTrack
                        clip: true
                        Rectangle {        // fills upwards
                            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                            height: parent.height * fader.frac
                            radius: 18
                            color: "#ffffff"
                            visible: height > 0
                        }
                    }
                    Icon {
                        id: ico
                        anchors { bottom: track.bottom; bottomMargin: 10; horizontalCenter: parent.horizontalCenter }
                        z: 2
                        text: fader.modelData.icon
                        font.pixelSize: 28
                        color: fader.frac > 0.14 ? "#1c1c1e" : "#ffffff"
                    }
                    Text {
                        id: label
                        anchors { bottom: parent.bottom; bottomMargin: 10; horizontalCenter: parent.horizontalCenter }
                        width: parent.width - 4
                        horizontalAlignment: Text.AlignHCenter
                        fontSizeMode: Text.HorizontalFit
                        minimumPixelSize: 9
                        text: fader.modelData.name
                        color: Theme.qsInkVariant
                        font { family: Theme.font; pixelSize: 12 }
                    }
                    MouseArea {
                        id: drag
                        anchors.fill: parent
                        preventStealing: true
                        function set(my) {
                            const y = mapToItem(track, 0, my).y
                            fader.dragFrac = Math.max(0, Math.min(1, 1 - y / track.height))
                            Sounds.set(fader.modelData.kind, fader.dragFrac)
                        }
                        onPressed: m => set(m.y)
                        onPositionChanged: m => { if (pressed) set(m.y) }
                        onReleased: Sounds.toAndroid(fader.modelData.kind)
                        onCanceled: Sounds.toAndroid(fader.modelData.kind)
                    }
                }
            }
        }
    }
}
