// Volume, Android style: the hardware keys (Hyprland binds
// XF86AudioRaiseVolume / LowerVolume to wpctl, 5 % a press) change the
// volume and this bar slides in on the right edge. While it shows, drag on
// it (or tap) to set the volume; a tap on the speaker icon (its bottom end)
// mutes / unmutes. A black pill, the mint #00ffb7 level inside it with a
// black border all round, thick and round as the faders of SoundPanel.qml (white when muted). It hides 2.5 s after
// the last change or touch, or at once on a touch anywhere else (which
// still reaches whatever is there).
//
// "negro": as the faders of SoundPanel.qml there, a thin line with the cyan
// level inside, a faint scale, an orange mark on the level and no figure.
//
// The speaker icon is the laptop island's (VolumeIcon.qml): its waves grow
// one after another with the level, smoothed over 220 ms.
//
// Shown on any change of the default sink's volume or mute (keys, this
// bar, another app), except in the first seconds after start (PipeWire
// reporting the current value).
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQuick

PanelWindow {
    id: root

    readonly property real vol: Status.volume
    readonly property bool muted: Status.muted

    property bool shown: false
    property bool ready: false          // ignore the values PipeWire reports at start
    Timer { running: true; interval: 3000; onTriggered: root.ready = true }
    function poke() { if (!ready || Sounds.panelOpen || Sounds.switching) return; shown = true; hideTimer.restart() }
    onVolChanged: poke()
    onMutedChanged: poke()
    Timer { id: hideTimer; interval: 2500; onTriggered: if (!drag.active) root.shown = false }

    // ── A touch outside hides it ────────────────────────────────────────
    // While it shows, ask Hyprland where the last finger was (`touchpos`,
    // PhoneTouch.cpp in the plugin): that covers the apps, the keyboard and
    // the shell's own windows, without taking the touch from them.
    property string lastTouch: ""       // "" = first answer: where it was before
    onShownChanged: lastTouch = ""
    Timer {
        interval: 120; repeat: true; triggeredOnStart: true
        running: root.shown
        onTriggered: touchAsk.running = true
    }
    Process {
        id: touchAsk
        command: ["hyprctl", "touchpos"]
        stdout: StdioCollector { onStreamFinished: root.touchAt(text.trim()) }
    }
    function touchAt(pos) {
        const m = pos.match(/^(-?\d+), (-?\d+)$/)
        if (!m || !shown || pos === lastTouch) return
        const first = lastTouch === ""
        lastTouch = pos
        if (first || drag.active) return
        const p = slide.mapFromItem(null, +m[1] - (screen.width - width), +m[2])
        const slack = 12
        if (p.x < -slack || p.x > slide.width + slack || p.y < -slack || p.y > slide.height + slack) {
            hideTimer.stop()
            shown = false
        }
    }

    // the smoothed level for the icon (the laptop's animLevel)
    property real animLevel: vol * 100
    Behavior on animLevel { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

    anchors { right: true; top: true; bottom: true }
    implicitWidth: 92
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "nx769j-volume"
    TouchLog { name: "nx769j-volume" }   // press log (TouchLog.qml)
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    visible: shown || slide.x < width
    mask: Region { item: root.shown ? slide : none }
    Item { id: none; width: 0; height: 0 }

    readonly property color mint: "#00ffb7"
    readonly property bool lines: Theme.name === "negro" || Theme.side        // its colours, here also with the panel closed

    // everything slides in from the right edge
    Item {
        id: slide
        width: track.width
        height: track.height
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: -40
        x: root.shown ? parent.width - width - 14 : parent.width + 8
        opacity: root.shown ? 1 : 0
        Behavior on x { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
        Behavior on opacity { NumberAnimation { duration: 200 } }

        // ── The bar: black all round like a border, the mint level inside ─
        Item {
            id: track
            width: 68; height: 300
            scale: root.shown ? 1 : 0.8
            transformOrigin: Item.Right
            Behavior on scale { NumberAnimation { duration: 380; easing.type: Easing.OutBack } }
            readonly property real inset: root.lines ? 5 : 8             // the black border around the level
            readonly property real iconZone: width      // the round bottom end, where the icon is

            Rectangle {     // the black body
                anchors.fill: parent
                radius: root.lines ? width / 2 : Theme.r(30)
                color: root.lines ? Theme.frost : Theme.pick("#e6000000", Theme.qsPanel)
                border.width: Theme.line(1)
                border.color: root.lines ? Theme.hair : Theme.edge("#333333")
                HardShadow { off: 5 }
            }
            Repeater {      // the scale, one mark each 10 %
                model: root.lines ? 9 : 0
                Rectangle {
                    required property int index
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: track.inset + (track.height - 2 * track.inset) * (index + 1) / 10
                    visible: y < fill.y - 8
                    width: index === 4 ? 18 : 8; height: 1
                    color: Theme.hair
                }
            }
            Rectangle {     // the level, in orange, just over it
                visible: root.lines && y > 14
                anchors.horizontalCenter: parent.horizontalCenter
                y: fill.y - 8
                width: drag.active ? 30 : 18; height: 2; radius: 1
                Behavior on width { NumberAnimation { duration: 200; easing.type: Easing.OutBack } }
                color: Theme.orange
            }

            // the level, from the bottom, inside the black; never below its
            // round end, which holds the icon
            Rectangle {
                id: fill
                anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: track.inset }
                width: parent.width - 2 * track.inset
                height: Math.max(width, (parent.height - 2 * track.inset) * root.vol)
                radius: root.lines ? (drag.active ? 16 : width / 2) : Theme.r(drag.active ? 18 : 22)
                Behavior on radius { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                Rectangle {     // the grip
                    visible: !root.muted && !root.lines
                    anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 7 }
                    width: drag.active ? 28 : 18; height: 4; radius: 2
                    Behavior on width { NumberAnimation { duration: 200; easing.type: Easing.OutBack } }
                    color: "#59000000"
                }
                color: root.lines ? (root.muted ? "transparent" : Theme.sky) : root.muted ? Theme.pick("#ffffff", "#9a9a9a") : Theme.pick(root.mint, Theme.qsAccent)
                border { width: Theme.neo ? 2 : root.lines && root.muted ? 1 : 0; color: root.lines ? Theme.hair : Theme.ink }
                opacity: root.muted && !Theme.neo && !root.lines ? 0.4 : 1
                Behavior on height { enabled: !drag.active; NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                Behavior on color { ColorAnimation { duration: 200 } }
                Behavior on opacity { NumberAnimation { duration: 200 } }
            }

            // percentage at the top
            Text {
                visible: !root.lines
                anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 22 }
                text: Math.round(root.vol * 100)
                color: fill.height > parent.height - 2 * track.inset - 34 && !root.muted ? "#000000" : Theme.fg
                font { family: Theme.barFont; pixelSize: 15; bold: true }
            }

            // the speaker (the laptop's icon and animation); tap it: mute
            VolumeIcon {
                anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom
                          bottomMargin: (track.iconZone - height) / 2 }
                width: 22; height: 14
                scale: 1.8
                level: root.animLevel
                muted: root.muted
                tintOnMute: false
                thin: root.lines
                iconColor: root.lines && root.muted ? Theme.tone("#ffffff") : "#000000"
                muteColor: root.lines ? Theme.orange : "#000000"
            }

            // drag anywhere on it: the volume follows the finger; a tap on
            // the icon mutes / unmutes, a tap elsewhere sets the volume
            DragHandler {
                id: drag
                target: null
                xAxis.enabled: false
                dragThreshold: 6
                onActiveChanged: active ? hideTimer.stop() : hideTimer.restart()
                onCentroidChanged: if (active) root.setFrom(centroid.position.y)
            }
            TapHandler {
                onTapped: eventPoint => {
                    if (eventPoint.position.y > track.height - track.iconZone) Status.toggleMute()
                    else root.setFrom(eventPoint.position.y)
                    hideTimer.restart()
                }
            }
        }
    }

    function setFrom(y) {
        const h = track.height - 2 * track.inset     // the level's travel, inside the border
        Status.setVolume(Math.max(0, Math.min(1, (track.height - track.inset - y) / h)))
        hideTimer.restart()
    }

}
