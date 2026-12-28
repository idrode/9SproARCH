// A round colour button of the Hyprland menu's border page (SettingsPanel.qml).
import QtQuick

Rectangle {
    id: dot
    property color c0
    property color c1
    property bool current: false
    property string glyph           // shown when it is not the chosen one
    property string icon
    signal clicked()
    // black on light colours, white on dark ones
    readonly property color ink: c0.a > 0.5 && 0.3 * c0.r + 0.59 * c0.g + 0.11 * c0.b > 0.5 ? "#101010" : c0.a < 0.1 ? Theme.fg : "#ffffff"
    width: 48; height: 48
    radius: Theme.r(current ? 16 : 24)       // the chosen one, a squircle
    Behavior on radius { NumberAnimation { duration: 350; easing.type: Easing.BezierSpline
                                          easing.bezierCurve: [0.42, 1.67, 0.21, 0.9, 1, 1] } }
    border { width: Theme.neo ? (current ? 5 : 3) : ink == "#ffffff" ? 1.5 : 0; color: Theme.edge(current ? "#ffffff" : "#8e8e93") }
    gradient: Gradient {
        orientation: Gradient.Horizontal
        GradientStop { position: 0; color: dot.c0 }
        GradientStop { position: 1; color: dot.c1 }
    }
    Icon {
        anchors.centerIn: parent
        visible: text !== ""
        text: dot.current ? "check" : dot.icon
        font.pixelSize: 26; color: dot.ink
    }
    Text {
        anchors.centerIn: parent
        visible: !dot.current
        text: dot.glyph
        color: dot.ink
        font { family: Theme.font; pixelSize: 22; weight: Font.Medium }
    }
    MouseArea { anchors.fill: parent; onClicked: dot.clicked() }
}
