// A round avatar: the contact's photo, or the initials coloured by the name.
// `crop` ({ x, y, size }, fractions of the picture) shows only that square
// of `photo`: a photo just chosen in the form, not saved yet.
import QtQuick
import QtQuick.Effects
import Telefono

Rectangle {
    id: root
    property string name: ""
    property string photo: ""
    property var crop: null
    property int size: 44
    width: size; height: size
    radius: size / 2
    readonly property color tint: Theme.avatarColor(name)
    readonly property bool hasPhoto: photo !== "" && pic.status === Image.Ready
    color: hasPhoto ? "transparent" : Qt.rgba(tint.r, tint.g, tint.b, 0.18)
    border.width: hasPhoto ? 0 : 1
    border.color: Qt.rgba(tint.r, tint.g, tint.b, 0.35)
    function initials(n) {
        const w = n.trim().split(/\s+/).filter(x => x.length > 0)
        if (w.length === 0) return "?"
        return (w[0][0] + (w.length > 1 ? w[w.length - 1][0] : "")).toUpperCase()
    }
    readonly property bool known: /[a-z]/i.test(name) && name !== "Número oculto"
    Sym {
        anchors.centerIn: parent
        visible: !root.hasPhoto && !root.known
        text: "person"; filled: true; color: root.tint; font.pixelSize: root.size * 0.56
    }
    T {
        anchors.centerIn: parent
        visible: !root.hasPhoto && root.known
        text: root.initials(root.name)
        color: root.tint
        font.pixelSize: root.size * 0.38
        font.weight: Font.DemiBold
    }

    // the picture, drawn into a layer and cut to the circle
    Item {
        id: frame
        anchors.fill: parent
        visible: false
        layer.enabled: root.photo !== ""
        Image {
            id: pic
            source: root.photo
            asynchronous: true
            autoTransform: true
            cache: true
            // a cropped photo is placed so the chosen square fills the circle
            readonly property real k: root.crop ? root.size / (root.crop.size * Math.max(1, implicitWidth)) : 0
            sourceSize: root.crop ? undefined : Qt.size(root.size * 2, root.size * 2)
            fillMode: root.crop ? Image.Stretch : Image.PreserveAspectCrop
            x: root.crop ? -root.crop.x * implicitWidth * k : 0
            y: root.crop ? -root.crop.y * implicitHeight * k : 0
            width: root.crop ? implicitWidth * k : root.size
            height: root.crop ? implicitHeight * k : root.size
        }
    }
    Item {
        id: mask
        anchors.fill: parent
        visible: false
        layer.enabled: true
        Rectangle { anchors.fill: parent; radius: width / 2 }
    }
    MultiEffect {
        anchors.fill: parent
        visible: root.hasPhoto
        source: frame
        maskEnabled: true
        maskSource: mask
        maskThresholdMin: 0.5
        maskSpreadAtMin: 1.0
    }
}
