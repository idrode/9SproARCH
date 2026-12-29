// The screen translated (Translator.qml), over everything: the picture stays
// still, a line goes down it while it is read, and the text changes in its
// place. A touch: the original and back. A swipe, or the cross: close.
import Quickshell
import Quickshell.Wayland
import QtQuick

PanelWindow {
    id: win
    visible: Translator.active
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "nx769j-translate"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    readonly property bool working: Translator.stage === "work"
    readonly property var a: Translator.answer
    readonly property bool ready: Translator.stage === "done" && a.text !== undefined
    property bool original: false
    property bool copied: false
    onVisibleChanged: { original = false; copied = false }

    Image {
        anchors.fill: parent
        source: Translator.before
        cache: false; asynchronous: true
        fillMode: Image.Stretch
    }
    Image {
        anchors.fill: parent
        source: Translator.after
        cache: false; asynchronous: true
        fillMode: Image.Stretch
        opacity: win.ready && status === Image.Ready && !win.original ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 220 } }
    }

    // reading
    Rectangle {
        id: beam
        visible: win.working
        width: parent.width; height: 120
        gradient: Gradient {
            GradientStop { position: 0; color: "transparent" }
            GradientStop { position: 0.97; color: Qt.rgba(Theme.sky.r, Theme.sky.g, Theme.sky.b, 0.35) }
            GradientStop { position: 1; color: Theme.sky }
        }
        SequentialAnimation on y {
            running: beam.visible
            loops: Animation.Infinite
            NumberAnimation { from: -beam.height; to: win.height; duration: 1400; easing.type: Easing.InOutSine }
        }
    }

    MouseArea {
        anchors.fill: parent
        property point from
        onPressed: m => from = Qt.point(m.x, m.y)
        onReleased: m => {
            if (Math.hypot(m.x - from.x, m.y - from.y) > 60) Translator.clear()
            else if (win.ready) win.original = !win.original
            else if (!win.working) Translator.clear()
        }
    }

    component Key: Rectangle {
        property string icon
        property color ink: "#ffffff"
        signal tapped()
        width: 48; height: 48; radius: Theme.r(24)
        color: tap.pressed ? "#33ffffff" : "transparent"
        Text {
            anchors.centerIn: parent
            text: parent.icon; color: parent.ink
            font.family: Theme.icons; font.pixelSize: 25
            font.variableAxes: { "FILL": 0, "wght": 300, "opsz": 24 }
        }
        MouseArea { id: tap; anchors.fill: parent; onClicked: parent.tapped() }
    }

    Rectangle {
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 34 }
        width: Math.min(row.width + 28, parent.width - 24)
        height: 60
        radius: Theme.r(30)
        color: "#f2000000"
        border.width: Theme.line(1)
        border.color: Theme.neo ? "#000000" : "#4dffffff"
        MouseArea { anchors.fill: parent }       // a touch beside a button is not one on the picture
        Row {
            id: row
            anchors.centerIn: parent
            spacing: 4
            Text {
                anchors.verticalCenter: parent.verticalCenter
                leftPadding: 12; rightPadding: 8
                font.family: Theme.font; font.pixelSize: 16
                color: win.a.error || win.a.missing ? Theme.orange : "#ffffff"
                text: win.working ? "Traduciendo…"
                    : win.a.error ? win.a.error
                    : win.a.missing ? "Falta descargar: " + win.a.name.toLowerCase()
                    : win.a.nothing ? win.a.nothing
                    : win.original ? "Original"
                    : win.copied ? "Copiado"
                    : (win.a.fromName || "") + " → " + (win.a.toName || "")
                elide: Text.ElideRight
                width: Math.min(implicitWidth, 330)
            }
            Key {
                visible: win.ready
                icon: "content_copy"; ink: Theme.sky
                onTapped: { Quickshell.execDetached(["wl-copy", "--", win.original ? win.a.original : win.a.text]); win.copied = true }
            }
            Key {
                visible: win.ready
                icon: "edit_note"; ink: Theme.sky        // the text, in the app
                onTapped: Translator.openApp(win.a.original)
            }
            Key {
                visible: !!win.a.missing
                icon: "download"; ink: Theme.orange
                onTapped: Translator.openApp("")
            }
            Key { icon: "close"; ink: Theme.orange; onTapped: Translator.clear() }
        }
    }
}
