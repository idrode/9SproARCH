// The sound panel (QuickPanelCard.qml): a card that
// takes the room the clock card gives up, with one upright fader for each
// kind of sound (Sounds.qml), thick and round as Android's. Each has its icon
// in a squircle at its foot (off when it is at 0), which the level grows out
// of; the one under the finger gets wider and the others make room.
import QtQuick

Item {
    id: sp

    property real side: 390      // the room it gets when open
    property real corner: 8
    readonly property real radius: corner     // for the focus ring

    property real t: 0
    property bool isOpen: false
    readonly property real e: Math.max(0, Math.min(1, t))
    signal entering()
    property int held: -1        // the fader under the finger
    visible: e > 0.001
    onIsOpenChanged: Sounds.panelOpen = isOpen

    function open()    { isOpen = true; entering(); anim.to = 1; anim.restart() }
    function close()   { if (!isOpen) return; isOpen = false; anim.to = 0; anim.restart() }
    function toggle()  { isOpen ? close() : open() }
    function dismiss() { isOpen = false; anim.stop(); t = 0 }
    NumberAnimation { id: anim; target: sp; property: "t"
                      duration: 420; easing.overshoot: 1.7
                      easing.type: sp.isOpen ? Easing.OutBack : Easing.InBack }

    HardShadow { off: 6 }
    Rectangle {
        anchors.fill: parent
        radius: sp.corner
        GlassEdge {}
        color: Theme.hue(Theme.slab, Theme.pick("#e6000000", Theme.white))
        border { width: Theme.line(1); color: Theme.edge("transparent") }
        clip: sp.e < 0.98

        Row {
            id: faders
            anchors.centerIn: parent
            width: sp.side - 28
            height: parent.height - 28
            opacity: Math.max(0, sp.e * 2 - 1)
            spacing: 8
            readonly property real room: width - 4 * spacing
            Repeater {
                model: [
                    { kind: "media", icon: "music_note",    off: "music_off" },
                    { kind: "call",  icon: "call",          off: "call" },
                    { kind: "ring",  icon: "ring_volume",   off: "ring_volume" },
                    { kind: "notif", icon: "notifications", off: "notifications_off" },
                    { kind: "alarm", icon: "alarm",         off: "alarm_off" },
                ]
                Item {
                    id: fader
                    required property var modelData
                    required property int index
                    readonly property bool held: sp.held === index
                    width: faders.room * (sp.held < 0 ? 0.2 : held ? 0.28 : 0.18)
                    Behavior on width { NumberAnimation { duration: 260; easing.type: Easing.OutBack } }
                    height: parent.height

                    property real dragFrac: 0
                    readonly property real frac: drag.pressed ? dragFrac
                        : Math.max(0, Math.min(1, Sounds.level(modelData.kind)))
                    readonly property bool on: Math.round(frac * 100) > 0
                    property real k: 1
                    Rise { id: rise; item: fader; order: fader.index * 1.6 }
                    Connections { target: sp; function onEntering() { rise.restart() } }

                    Text {
                        id: pct
                        anchors { top: parent.top; horizontalCenter: parent.horizontalCenter }
                        visible: !Theme.mango       // "negro": no figures (user request)
                        height: visible ? 24 : 0
                        verticalAlignment: Text.AlignVCenter
                        text: Math.round(fader.frac * 100)
                        color: fader.held ? Theme.pick(Theme.qsAccent, Theme.neoOrangeText) : Theme.qsInk
                        scale: fader.held ? 1.3 : 1
                        Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutBack } }
                        font { family: Theme.font; pixelSize: 15; weight: Font.Medium }
                    }
                    Rectangle {
                        id: track
                        anchors { top: pct.bottom; topMargin: pct.visible ? 6 : 0; bottom: parent.bottom
                                  left: parent.left; right: parent.right }
                        radius: Theme.hue(width / 2, Theme.r(24))
                        color: Theme.hue("transparent", Theme.win("#24ffffff", Theme.qsTrack))
                        border { width: Theme.pad ? 0 : Theme.hue(1, Theme.line(0)); color: Theme.hue(Theme.hair, Theme.ink) }
                        readonly property real foot: 60       // the icon's squircle: the level starts at its top
                        readonly property real travel: height - foot
                        Repeater {         // "negro": a faint scale, one mark each 10 %
                            model: Theme.thin ? 9 : 0
                            Rectangle {
                                required property int index
                                anchors.horizontalCenter: parent.horizontalCenter
                                y: track.travel * (index + 1) / 10
                                width: index === 4 ? 18 : 8; height: 1
                                color: Theme.hair
                            }
                        }
                        Rectangle {        // grows out of the foot
                            // "negro": a shape of its own inside the line of the track
                            readonly property real inset: Theme.thin ? 5 : 0
                            visible: fader.on || !Theme.mango
                            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: inset }
                            height: -2 * inset + Math.max(0, Math.min(track.height, track.foot + track.travel * fader.frac * fader.k))
                            Behavior on height { enabled: !drag.pressed && !rise.running; NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                            radius: Theme.r(Theme.mango ? (fader.held && !Theme.pad ? 14 : width / 2) : 24)
                            Behavior on radius { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                            color: !fader.on ? Theme.win("#24ffffff", Theme.qsRow) : fader.modelData.kind === "media" ? Theme.pick(Theme.qsMint, Theme.mint) : Theme.qsWhite
                            border { width: Theme.pad ? 0 : Theme.hue(1, Theme.line(0)); color: Theme.hue(Theme.hair, Theme.ink) }
                            Behavior on color { ColorAnimation { duration: 180 } }
                            Rectangle {     // the grip
                                visible: fader.on && !Theme.mango
                                anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 7 }
                                width: fader.held ? 28 : 18; height: 4; radius: Theme.r(2)
                                Behavior on width { NumberAnimation { duration: 200; easing.type: Easing.OutBack } }
                                color: Theme.pick("#59000000", Theme.ink)
                            }
                        }
                        Text {
                            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 13 }
                            text: fader.on ? fader.modelData.icon : fader.modelData.off
                            renderType: Text.NativeRendering      // as in Badge.qml
                            color: fader.on ? "#101012" : Theme.qsInk
                            scale: (0.4 + 0.6 * fader.k) * (fader.held ? 1.12 : 1)
                            font { family: Theme.icons; pixelSize: Theme.hue(28, 32); variableAxes: ({ "FILL": Theme.thin ? 0 : 1, "wght": Theme.thin ? (fader.on ? 400 : 300) : Theme.pad ? 500 : 700, "opsz": 24 }) }
                        }
                    }
                    MouseArea {
                        id: drag
                        anchors.fill: parent
                        preventStealing: true
                        property real y0: 0
                        property bool foot: false      // pressed on the icon: only a slide moves the level
                        function set(my) {
                            const y = mapToItem(track, 0, my).y
                            fader.dragFrac = Math.max(0, Math.min(1, 1 - (y - 9) / track.travel))
                            Sounds.set(fader.modelData.kind, fader.dragFrac)
                        }
                        function done() { sp.held = -1; Sounds.toAndroid(fader.modelData.kind) }
                        onPressed: m => {
                            fader.dragFrac = Math.max(0, Math.min(1, Sounds.level(fader.modelData.kind)))
                            sp.held = fader.index
                            y0 = m.y
                            foot = mapToItem(track, 0, m.y).y > track.travel + 9
                            if (!foot) set(m.y)
                        }
                        onPositionChanged: m => {
                            if (!pressed) return
                            if (foot && Math.abs(m.y - y0) < 8) return
                            foot = false
                            set(m.y)
                        }
                        onReleased: done()
                        onCanceled: done()
                    }
                }
            }
        }
    }
}
