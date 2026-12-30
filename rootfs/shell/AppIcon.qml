// An app icon as an iOS-style rounded square (the "continuous corner" look,
// radius ~22.4 % of the side). Used by the app drawer, the dock and the dock
// drag layer so they all look the same.
//  * Android apps (Droidloom icons, "droidloom-*") already come as a full
//    square: they fill the tile and are cropped to the iOS curve. So do ours
//    drawn with their own background (hyperV, cARMera, Fondos).
//  * Linux icons are mostly transparent glyphs (kitty, htop...): they get a
//    light tile behind them and sit inset on it.
import Quickshell
import QtQuick
import QtQuick.Effects

Item {
    id: root

    property string icon: ""
    readonly property real corner: Theme.r(width * 0.2237)
    readonly property bool bleed: icon.indexOf("droidloom-") === 0 || ["hyperv", "carmera", "nx769j-fondos", "nx769j-telefono", "nx769j-mensajes", "nx769j-wasap", "rmtube", "traductor", "legcord", "lemon"].indexOf(icon) >= 0
    readonly property url src: icon !== "" ? Quickshell.iconPath(icon, "application-x-executable") : ""

    implicitWidth: 60
    implicitHeight: 60
    width: implicitWidth
    height: width

    HardShadow { off: 4 }

    // tile behind glyph icons
    Rectangle {
        anchors.fill: parent
        radius: root.corner
        visible: !root.bleed
        gradient: Gradient {
            GradientStop { position: 0.0; color: "#ffffff" }
            GradientStop { position: 1.0; color: Theme.pick("#d9dbe3", "#ffffff") }
        }
    }

    Image {
        id: img
        anchors.centerIn: parent
        width: root.bleed ? root.width : Math.round(root.width * 0.74)
        height: width
        source: root.src
        sourceSize: Qt.size(root.width * 2, root.width * 2)
        fillMode: Image.PreserveAspectFit
        smooth: true
        asynchronous: true
        visible: !root.bleed
    }

    // Android icons: crop to the iOS curve
    Item {
        id: mask
        anchors.fill: parent
        visible: false
        layer.enabled: root.bleed
        Rectangle { anchors.fill: parent; radius: root.corner; color: "black" }
    }
    Image {
        id: full
        anchors.fill: parent
        source: root.bleed ? root.src : ""
        sourceSize: Qt.size(root.width * 2, root.width * 2)
        fillMode: Image.PreserveAspectCrop
        smooth: true
        asynchronous: true
        visible: false
        layer.enabled: root.bleed
    }
    MultiEffect {
        anchors.fill: parent
        source: full
        visible: root.bleed
        maskEnabled: true
        maskSource: mask
    }

    // hairline edge, like the glass border of iOS icons
    Rectangle {
        anchors.fill: parent
        radius: root.corner
        color: "transparent"
        border.width: Theme.line(1)
        border.color: Theme.edge("#26ffffff")
    }
}
