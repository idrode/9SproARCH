// The whole picture and, on it, the part that the lock screen shows: drag
// the frame, make it smaller with two fingers or from its corner.
import QtQuick
import Fondos

Item {
    id: root
    property var view                          // { x, y, zoom }: nx769j-scene's View
    signal changed(var view)
    readonly property real fit: Math.min((width - 24) / Math.max(1, Editor.photo_w), (height - 24) / Math.max(1, Editor.photo_h))
    // the frame, in the picture's pixels
    readonly property real cover: Math.max(1116 / Math.max(1, Editor.photo_w), 2480 / Math.max(1, Editor.photo_h))
    readonly property real fw: Math.min(Editor.photo_w, 1116 / cover / view.zoom)
    readonly property real fh: Math.min(Editor.photo_h, 2480 / cover / view.zoom)
    function put(x, y, zoom) {
        zoom = Math.max(1, Math.min(8, zoom))
        const w = Math.min(1, 1116 / cover / zoom / Editor.photo_w) / 2, h = Math.min(1, 2480 / cover / zoom / Editor.photo_h) / 2
        changed({ x: Math.max(w, Math.min(1 - w, x)), y: Math.max(h, Math.min(1 - h, y)), zoom: zoom })
    }
    Image {
        id: photo
        anchors.centerIn: parent
        width: Editor.photo_w * root.fit; height: Editor.photo_h * root.fit
        source: Editor.picture; cache: false; asynchronous: true
        Item {
            id: frame
            z: 1
            width: root.fw * root.fit; height: root.fh * root.fit
            x: root.view.x * photo.width - width / 2; y: root.view.y * photo.height - height / 2
            Rectangle { anchors { fill: parent; margins: -2 } color: "transparent"; border { width: 2; color: Theme.accent } radius: 4 }
            Repeater {                         // thirds
                model: 2
                Rectangle { required property int index; x: 0; width: frame.width; height: 1; y: frame.height * (index + 1) / 3; color: "#40ffffff" }
            }
            Rectangle { id: corner; x: parent.width - 13; y: parent.height - 13; width: 26; height: 26; radius: 13; color: Theme.accent }
        }
        // what is left out
        Rectangle { color: "#a8000000"; width: photo.width; height: Math.max(0, frame.y) }
        Rectangle { color: "#a8000000"; width: photo.width; y: frame.y + frame.height; height: Math.max(0, photo.height - y) }
        Rectangle { color: "#a8000000"; y: frame.y; height: frame.height; width: Math.max(0, frame.x) }
        Rectangle { color: "#a8000000"; y: frame.y; height: frame.height; x: frame.x + frame.width; width: Math.max(0, photo.width - x) }
    }
    Fingers {
        anchors.fill: parent
        property bool sizing: false
        onBegan: (x, y) => {
            const p = mapToItem(frame, x, y)
            sizing = Math.hypot(p.x - frame.width, p.y - frame.height) < 34
        }
        onMoved: (x, y, dx, dy) => {
            if (sizing) {
                const p = mapToItem(frame, x, y)
                root.put(root.view.x, root.view.y, root.view.zoom * frame.width / Math.max(20, 2 * p.x - frame.width))
            } else root.put(root.view.x + dx / photo.width, root.view.y + dy / photo.height, root.view.zoom)
        }
        // fingers apart: a bigger frame
        onPinched: (f, x, y, dx, dy) => root.put(root.view.x + dx / photo.width, root.view.y + dy / photo.height, root.view.zoom / f)
    }
}
