// Frame the photo: a square with the circle marked; drag to move, pinch to
// zoom. "Usar" gives the EditPage the square as fractions of the picture.
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Effects
import Contactos

Item {
    id: page
    property Item target
    property string source: ""

    Rectangle { anchors.fill: parent; color: Theme.bg }

    readonly property real side: width - 32
    readonly property real iw: Math.max(1, img.implicitWidth)
    readonly property real ih: Math.max(1, img.implicitHeight)
    // smallest scale that still covers the square
    readonly property real k0: side / Math.min(iw, ih)
    property real zoom: 1
    property real px: 0
    property real py: 0
    readonly property real dw: iw * k0 * zoom
    readonly property real dh: ih * k0 * zoom
    function clampPos() {
        px = Math.min(0, Math.max(side - dw, px))
        py = Math.min(0, Math.max(side - dh, py))
    }
    function center() { zoom = 1; px = (side - iw * k0) / 2; py = (side - ih * k0) / 2 }
    // zoom about a point of the square
    function zoomTo(z, cx, cy) {
        z = Math.max(1, Math.min(6, z))
        const f = z / zoom
        px = cx - (cx - px) * f
        py = cy - (cy - py) * f
        zoom = z
        clampPos()
    }

    Item {
        id: bar
        width: parent.width; height: 76
        Rectangle {
            x: 12; y: 14; width: 48; height: 48; radius: 24
            color: backTap.pressed ? Theme.cardPress : Theme.card
            Sym { anchors.centerIn: parent; text: "arrow_back" }
            MouseArea { id: backTap; anchors.fill: parent; onClicked: stack.pop() }
        }
        T {
            anchors.horizontalCenter: parent.horizontalCenter; y: 14; height: 48
            text: "Encuadrar"; font.pixelSize: 18; font.weight: Font.DemiBold
        }
        Rectangle {
            anchors.right: parent.right; anchors.rightMargin: 12; y: 14
            width: 96; height: 48; radius: 24
            readonly property bool ok: img.status === Image.Ready
            color: ok ? (useTap.pressed ? "#00d99c" : Theme.accent) : Theme.card
            T { anchors.centerIn: parent; text: "Usar"; font.weight: Font.DemiBold; color: parent.ok ? Theme.accentInk : Theme.fgFaint }
            MouseArea {
                id: useTap; anchors.fill: parent; enabled: parent.ok
                onClicked: {
                    page.target.photoNew = { path: page.source, x: -page.px / page.dw, y: -page.py / page.dh, size: page.side / page.dw }
                    page.target.photoRemove = false
                    stack.pop(page.target)
                }
            }
        }
    }

    Item {
        id: view
        x: 16; y: bar.height + 40
        width: page.side; height: page.side
        clip: true
        // the photo, drawn twice: darkened everywhere, then as it is inside
        // the circle (no translucent sheet on top: some renderers lose it)
        Item {
            id: pic
            anchors.fill: parent
            visible: false
            layer.enabled: true
            Image {
                id: img
                source: page.source
                asynchronous: true
                autoTransform: true
                // big pictures decoded smaller: the crop is kept in fractions
                sourceSize: Qt.size(2048, 2048)
                x: page.px; y: page.py
                width: page.dw; height: page.dh
                onStatusChanged: if (status === Image.Ready) page.center()
            }
        }
        Item {
            id: hole
            anchors.fill: parent
            visible: false
            layer.enabled: true
            Rectangle { anchors.fill: parent; radius: width / 2 }
        }
        MultiEffect {
            anchors.fill: parent
            source: pic
            brightness: -0.55
            saturation: -0.3
        }
        MultiEffect {
            anchors.fill: parent
            source: pic
            maskEnabled: true
            maskSource: hole
            maskThresholdMin: 0.5
            maskSpreadAtMin: 1.0
        }
        Rectangle {
            anchors.fill: parent
            radius: width / 2
            color: "transparent"
            border.width: 2
            border.color: "#ccffffff"
        }
        DragHandler {
            id: drag
            target: null
            property real sx: 0
            property real sy: 0
            onActiveChanged: if (active) { sx = page.px; sy = page.py }
            onActiveTranslationChanged: if (active) {
                page.px = sx + activeTranslation.x
                page.py = sy + activeTranslation.y
                page.clampPos()
            }
        }
        PinchHandler {
            target: null
            property real sz: 1
            onActiveChanged: if (active) sz = page.zoom
            onActiveScaleChanged: if (active) page.zoomTo(sz * activeScale, centroid.position.x, centroid.position.y)
        }
        // a double tap zooms in / back out
        TapHandler {
            onDoubleTapped: ev => page.zoom > 1.01 ? page.center() : page.zoomTo(2.5, ev.position.x, ev.position.y)
        }
        BusyIndicator { anchors.centerIn: parent; running: img.status === Image.Loading }
    }
    T {
        anchors { top: view.bottom; topMargin: 20; horizontalCenter: parent.horizontalCenter }
        text: img.status === Image.Error ? "No se pudo abrir la foto" : "Arrastra para mover · pellizca para acercar"
        color: Theme.fgDim; font.pixelSize: 14
    }
}
