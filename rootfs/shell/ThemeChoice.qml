// (a button of the theme page, SettingsPanel.qml)
// A theme to choose: a small phone drawn in its own looks, whatever the
// one in use.
import QtQuick
import QtQuick.Layouts

Rectangle {
    id: tc
    property string key
    property string title
    property string hint
    readonly property bool brutal: key === "neo"
    readonly property bool sided: key === "noctara"
    readonly property bool current: Theme.name === key
    Layout.fillWidth: true
    Layout.rightMargin: Theme.hard ? 5 : 0       // its shadow
    implicitHeight: 168
    radius: Theme.r(20)
    color: themeTap.pressed ? Theme.hue("#29ffffff", Theme.pick("#2c2c2e", Theme.mint)) : current ? Theme.hue("transparent", Theme.pick("#3a3a3c", Theme.qsWhite)) : Theme.hue("transparent", Theme.pick("#1c1c1e", "#ffffff"))
    border { width: Theme.neo ? 3 : current ? Theme.hue(1.5, 2) : Theme.hue(1, 0); color: Theme.mango && !current ? Theme.hair : Theme.edge(Theme.qsMint) }
    HardShadow { off: 5 }

    Rectangle {
        id: mini
        x: 16; anchors.verticalCenter: parent.verticalCenter
        width: 78; height: 136
        radius: tc.brutal || tc.sided ? 0 : 12
        color: tc.brutal ? "#ffffff" : tc.sided ? Theme.sSurface : "#000000"
        border { width: tc.brutal ? 3 : 1; color: tc.brutal ? "#000000" : "#5a5a5e" }
        Rectangle {
            visible: tc.brutal
            width: parent.width; height: 17; color: "#00ffff"
            border { width: 3; color: "#000000" }
        }
        Rectangle {     // its bar on the left
            visible: tc.sided
            x: 1; y: 1; width: 13; height: parent.height - 2; color: Theme.sCard
            Rectangle { x: 4; y: 5; width: 5; height: 5; color: Theme.sAccent }
            Rectangle { x: 4; y: 60; width: 5; height: 14; color: Theme.sText }
            Rectangle { x: 4; y: 120; width: 5; height: 5; color: Theme.sError }
        }
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: !tc.sided
            y: 4; width: 28; height: 9
            radius: tc.brutal || tc.sided ? 0 : 4.5
            color: tc.brutal ? "#ffffff" : "#242426"
            border { width: tc.brutal ? 2 : 0; color: "#000000" }
        }
        Grid {
            anchors.horizontalCenter: parent.horizontalCenter; anchors.horizontalCenterOffset: tc.sided ? 6 : 0
            y: 30
            columns: 2; spacing: 8
            Repeater {
                model: tc.brutal ? ["#00ffff", "#ffffff", "#00ffb7", "#00ffff"]
                                 : tc.sided ? [String(Theme.sPrimary), String(Theme.sPrimary), String(Theme.sCard), String(Theme.sCard)]
                                 : tc.key === "negro" ? ["#74c9c6", "#ffffff", "#26282a", "#fb8b24"]
                                 : ["#00ffb7", "#ffffff", "#1a1a1a", "#00ffb7"]
                Item {
                    required property string modelData
                    width: 24; height: 19
                    Rectangle { visible: tc.brutal || tc.sided; x: 3; y: 3; width: 24; height: 19; color: tc.sided ? Theme.sShadow : "#000000" }
                    Rectangle { anchors.fill: parent; radius: tc.brutal || tc.sided ? 0 : 8; color: parent.modelData
                                border { width: tc.brutal ? 2 : 0; color: "#000000" } }
                }
            }
        }
        Rectangle {
            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 12 }
            width: 56; height: 20
            radius: tc.brutal || tc.sided ? 0 : 10
            color: tc.brutal ? "#00ffff" : tc.sided ? Theme.sCard : "#242426"
            border { width: tc.brutal ? 2 : 0; color: "#000000" }
        }
    }
    Column {
        anchors { left: mini.right; leftMargin: 16; right: mark.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
        spacing: 4
        Text {
            width: parent.width
            text: tc.title; color: Theme.fg; elide: Text.ElideRight
            font { family: Theme.font; pixelSize: 18; weight: Theme.neo ? Font.Black : Font.Medium }
        }
        Text {
            width: parent.width
            text: tc.hint; color: Theme.pick("#a6a6ab", Theme.qsMuted); wrapMode: Text.WordWrap
            font { family: Theme.font; pixelSize: 13 }
        }
    }
    Icon {
        id: mark
        anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter }
        text: tc.current ? "check" : ""
        width: 26
        font.pixelSize: 26; color: Theme.fg
    }
    MouseArea { id: themeTap; anchors.fill: parent; onClicked: Theme.setTheme(tc.key) }
}
