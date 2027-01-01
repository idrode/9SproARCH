// A widget of the home screen: the song of Lemon (Media.qml), or the last one,
// with its keys. Home.qml has the touches (a long press moves it) and asks
// `tapped` what was under the finger.
import QtQuick

Rectangle {
    id: w
    property point down: Qt.point(-1, -1)      // the finger, while pressed
    readonly property bool some: Media.lastTitle !== ""
    radius: Theme.r(26)
    color: Theme.name === "negro" ? Theme.frost : Theme.pick("#000000", Theme.white)
    border.width: Theme.name === "negro" ? 1 : Theme.line(0); border.color: Theme.name === "negro" ? Theme.hair : Theme.ink
    HardShadow { off: 5 }

    function keyAt(px, py) {
        const x = px - keys.x + 3
        if (x < 0) return ""
        const k = ["heart", "previous", "toggle", "next"][Math.min(3, Math.floor(x / (keys.width + 6) * 4))]
        return some ? k : k === "toggle" || k === "next" ? "app" : ""
    }
    function tapped(px, py) {
        const k = keyAt(px, py)
        if (k === "toggle") Media.toggle()
        else if (k === "heart") Media.order("heart")
        else if (k === "previous" || k === "next") Media.order(k)
        else Media.open()
    }

    CoverArt { id: cover; size: parent.height - 24; anchors { left: parent.left; leftMargin: 12; verticalCenter: parent.verticalCenter } }
    Column {
        anchors { left: cover.right; leftMargin: 14; right: w.some ? keys.left : parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
        spacing: 3
        Label { width: parent.width; text: w.some ? Media.lastTitle : "Lemon"; textFormat: Text.PlainText; font.pixelSize: 17; font.weight: Font.Bold; elide: Text.ElideRight }
        Label { width: parent.width; text: w.some ? Media.lastArtist : "Toca para buscar música"; textFormat: Text.PlainText; font.pixelSize: 13; color: Theme.fgDim; elide: Text.ElideRight }
    }
    Row {
        id: keys
        visible: w.some
        anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
        Repeater {
            model: ["heart", "previous", "toggle", "next"]
            Rectangle {
                id: key
                required property string modelData
                readonly property bool main: modelData === "toggle"
                readonly property bool pressed: w.down.x >= 0 && w.keyAt(w.down.x, w.down.y) === modelData
                width: 48; height: 48; radius: Theme.r(24)
                color: main ? Theme.pick(Theme.mint, Theme.cyan) : pressed ? Theme.qsTrack : "transparent"
                border { width: main ? Theme.line(0) : 0; color: Theme.ink }
                scale: pressed ? 0.9 : 1
                Behavior on scale { NumberAnimation { duration: 100 } }
                Icon {
                    anchors.centerIn: parent
                    text: ({ heart: "favorite", previous: "skip_previous", next: "skip_next", toggle: Media.playing ? "pause" : "play_arrow" })[key.modelData]
                    filled: key.modelData !== "heart" || Media.saved
                    font.pixelSize: key.modelData === "heart" ? 25 : 31
                    renderType: Text.NativeRendering
                    color: key.main ? Theme.qsMintInk : key.modelData === "heart" ? (Media.saved ? Theme.pick(Theme.mint, Theme.ink) : Theme.fgDim) : Theme.fg
                }
            }
        }
    }
}
