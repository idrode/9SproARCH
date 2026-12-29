// The "tarjeta" theme's finish, iPad-like: nothing but a hairline of light
// round a translucent item. It takes no touches. (sunken, drop and shadow are
// what the neobrutalist finish used; kept so it can come back.)
import QtQuick

Rectangle {
    property bool sunken: false
    property real drop: 0
    property color shadow: "transparent"
    anchors.fill: parent
    z: 8
    visible: Theme.glass && !Theme.mango
    radius: parent && parent.radius !== undefined ? parent.radius : 26
    color: "transparent"
    border { width: 1; color: "#1fffffff" }
}
