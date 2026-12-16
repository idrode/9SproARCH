// The island's small player: cover, title and artist, previous / play /
// next, and the song's progress, which a finger can drag.
import QtQuick

Item {
    id: root
    property bool active: false     // on screen: only then is the position read
    readonly property var player: Media.player
    readonly property real length: player && player.lengthSupported ? player.length : 0

    implicitHeight: 64 + 10 + 28

    // Quickshell does not announce the position as it advances
    Timer {
        interval: 500; repeat: true; triggeredOnStart: true
        running: root.active && root.player !== null && Media.playing
        onTriggered: root.player.positionChanged()
    }

    CoverArt { id: cover; size: 64 }

    Column {
        anchors { left: cover.right; leftMargin: 14; right: buttons.left; rightMargin: 8
                  verticalCenter: cover.verticalCenter }
        spacing: 3
        Label {
            width: parent.width
            text: Media.title
            textFormat: Text.PlainText
            font.pixelSize: 18; font.weight: Font.Bold
            elide: Text.ElideRight
        }
        Label {
            width: parent.width
            text: Media.artist
            textFormat: Text.PlainText
            font.pixelSize: 14
            color: Theme.fgDim
            elide: Text.ElideRight
            visible: text !== ""
        }
    }

    component Key: Rectangle {
        id: key
        property string glyph
        property bool main: false
        property bool usable: true
        signal pressed()
        width: 52; height: 52
        radius: Theme.r(26)
        opacity: usable ? 1 : 0.35
        color: main ? Theme.qsMint : tap.pressed ? Theme.qsTrack : "transparent"
        border { width: main ? Theme.line(0) : 0; color: Theme.ink }
        scale: tap.pressed ? 0.92 : 1
        Behavior on scale { NumberAnimation { duration: 100 } }
        Icon {
            anchors.centerIn: parent
            text: key.glyph
            font.pixelSize: 32
            // the default renderer leaves holes in the filled glyphs this big
            renderType: Text.NativeRendering
            color: key.main ? Theme.qsMintInk : Theme.fg
        }
        TapHandler { id: tap; enabled: key.usable; onTapped: key.pressed() }
    }

    Row {
        id: buttons
        anchors { right: parent.right; verticalCenter: cover.verticalCenter }
        spacing: 4
        Key {
            glyph: "skip_previous"
            usable: root.player !== null && root.player.canGoPrevious
            onPressed: root.player.previous()
        }
        Key {
            main: true
            glyph: Media.playing ? "pause" : "play_arrow"
            usable: root.player !== null && root.player.canTogglePlaying
            onPressed: root.player.togglePlaying()
        }
        Key {
            glyph: "skip_next"
            usable: root.player !== null && root.player.canGoNext
            onPressed: root.player.next()
        }
    }

    Item {
        id: seek
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        height: 28
        readonly property bool usable: root.player !== null && root.player.canSeek
                                       && root.player.positionSupported && root.length > 0
        property real dragFrac: 0
        readonly property real frac: drag.pressed ? dragFrac
            : root.length > 0 ? Math.max(0, Math.min(1, root.player.position / root.length)) : 0

        Label {
            id: now
            anchors { left: parent.left; verticalCenter: parent.verticalCenter }
            width: 40
            text: Media.clock(seek.frac * root.length)
            font.pixelSize: 12; color: Theme.fgDim
        }
        Label {
            id: total
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            width: 40
            horizontalAlignment: Text.AlignRight
            text: Media.clock(root.length)
            font.pixelSize: 12; color: Theme.fgDim
        }
        Rectangle {
            id: track
            anchors { left: now.right; right: total.left; leftMargin: 4; rightMargin: 4
                      verticalCenter: parent.verticalCenter }
            height: drag.pressed ? 10 : 6
            Behavior on height { NumberAnimation { duration: 120 } }
            radius: Theme.r(height / 2)
            color: Theme.pick(Theme.qsTrack, "#dcdcdc")
            Rectangle {
                width: parent.width * seek.frac; height: parent.height
                radius: parent.radius
                color: Theme.qsMint
            }
        }
        MouseArea {
            id: drag
            anchors { fill: track; topMargin: -12; bottomMargin: -12 }
            enabled: seek.usable
            preventStealing: true
            function set(x) { seek.dragFrac = Math.max(0, Math.min(1, x / width)) }
            onPressed: mouse => set(mouse.x)
            onPositionChanged: mouse => { if (pressed) set(mouse.x) }
            onReleased: root.player.position = seek.dragFrac * root.length
        }
    }
}
