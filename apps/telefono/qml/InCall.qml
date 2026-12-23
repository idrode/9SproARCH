// The call: who, how long, and the buttons. With two at once, the one that
// rings is on top.
import QtQuick
import Telefono

Rectangle {
    id: page
    color: Theme.bg
    MouseArea { anchors.fill: parent }          // nothing below gets the touches
    readonly property var call: win.live.find(c => c.state === 3 || c.state === 6) || win.live[0] || null
    readonly property var other: win.live.find(c => c !== call) || null
    readonly property bool rings: call !== null && (call.state === 3 || call.state === 6)
    property bool pad: false
    property string tones: ""
    onVisibleChanged: if (!visible) { pad = false; tones = "" }
    function status(c) {
        if (!c) return ""
        if (c.ending) return "Colgando…"
        if (c.state === 1) return "Llamando…"
        if (c.state === 2) return "Sonando…"
        if (c.state === 3) return "Llamada entrante"
        if (c.state === 6) return "Otra llamada entrante"
        if (c.state === 5) return "En espera"
        return c.answered ? Fmt.length(Math.max(0, Math.floor(win.now - c.answered))) : "En llamada"
    }

    Sym {
        x: 20; y: 24; text: "keyboard_arrow_down"; font.pixelSize: 32; color: Theme.fgDim
        MouseArea { anchors.fill: parent; anchors.margins: -14; onClicked: win.callHidden = true }
    }
    Column {
        id: head
        width: win.wide ? parent.width * 0.42 : parent.width
        y: win.wide ? (parent.height - height) / 2 : page.pad ? 90 : 150
        Behavior on y { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
        spacing: 12
        Avatar {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: !page.pad || win.wide
            size: win.wide ? 110 : 148
            name: page.call ? Fmt.who(page.call) : ""; photo: page.call ? page.call.photo || "" : ""
        }
        Item { width: 1; height: page.pad ? 0 : 10 }
        T {
            width: parent.width - 48; anchors.horizontalCenter: parent.horizontalCenter
            horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
            text: page.call ? Fmt.who(page.call) : ""
            font.pixelSize: 36; fontSizeMode: Text.HorizontalFit; minimumPixelSize: 20
        }
        T {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: page.call !== null && !!page.call.name
            text: page.call ? Fmt.number(page.call.number) : ""; color: Theme.fgDim; font.pixelSize: 16
        }
        T { anchors.horizontalCenter: parent.horizontalCenter; text: page.status(page.call); color: Theme.accent; font.pixelSize: 19 }
        T {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: page.other !== null
            text: page.other ? Fmt.who(page.other) + "  ·  " + page.status(page.other) : ""; color: Theme.fgDim
        }
        T {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: page.call !== null && page.call.state === 4 && !win.st.audio
            text: "El audio de la llamada no se ha activado"; color: Theme.danger; font.pixelSize: 14
        }
        T {
            visible: page.pad && !page.rings
            width: parent.width - 60; anchors.horizontalCenter: parent.horizontalCenter
            horizontalAlignment: Text.AlignHCenter; elide: Text.ElideLeft
            text: page.tones; font.pixelSize: 30; height: 40
        }
    }

    // tones
    Grid {
        visible: page.pad && !page.rings
        columns: 3; rowSpacing: 12; columnSpacing: 34
        readonly property int size: win.wide ? Math.min(64, (page.height - 160) / 4 - 12) : 84
        x: win.wide ? parent.width * 0.71 - width / 2 : (parent.width - width) / 2
        y: win.wide ? 14 : parent.height - 748
        Repeater {
            model: ["1", "2", "3", "4", "5", "6", "7", "8", "9", "*", "0", "#"]
            Rectangle {
                required property string modelData
                width: parent.size; height: width; radius: width / 2
                color: tTap.pressed ? Theme.accent : Theme.card
                T { anchors.centerIn: parent; text: parent.modelData; font.pixelSize: 32; color: tTap.pressed ? "#000000" : Theme.fg }
                MouseArea { id: tTap; anchors.fill: parent; onPressed: { page.tones += parent.modelData; Tel.order("dtmf", parent.modelData, "") } }
            }
        }
    }

    Column {
        x: win.wide ? parent.width * 0.42 : 0
        width: win.wide ? parent.width * 0.58 : parent.width
        anchors.bottom: parent.bottom; anchors.bottomMargin: win.wide ? 18 : 90
        spacing: win.wide ? 20 : 56
        Row {
            visible: !page.rings
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 44
            RoundButton { icon: win.st.muted ? "mic_off" : "mic"; label: "Silenciar"; on: !!win.st.muted; enabled: !!win.st.audio; size: win.wide ? 62 : 80; onTapped: Tel.order("mute", "", "") }
            RoundButton { icon: "dialpad"; label: "Teclado"; on: page.pad; size: win.wide ? 62 : 80; onTapped: page.pad = !page.pad }
            RoundButton { icon: "volume_up"; label: "Altavoz"; on: !!win.st.speaker; enabled: !!win.st.audio; size: win.wide ? 62 : 80; onTapped: Tel.order("speaker", "", "") }
        }
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 120
            RoundButton {
                icon: "call_end"; label: page.rings ? "Rechazar" : ""; back: "#ff453a"; ink: "#ffffff"; size: win.wide ? 70 : 88
                enabled: page.call !== null && !page.call.ending && page.call.id !== ""
                onTapped: Tel.order("hangup", page.call.id, "")
            }
            RoundButton {
                visible: page.rings
                icon: "call"; label: page.other ? "Colgar y contestar" : "Contestar"; back: Theme.accent; ink: Theme.accentInk; size: win.wide ? 70 : 88
                onTapped: Tel.order("answer", "", "")
            }
        }
    }
}
