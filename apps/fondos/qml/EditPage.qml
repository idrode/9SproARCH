// The picture's layers: which go in front of the clock, touched up with the
// finger, and the lock screen as it will be ("Ver").
import QtQuick
import QtQuick.Controls.Basic
import Fondos

Item {
    id: page
    property string tool: "layers"             // layers | add | erase | see
    readonly property bool see: tool === "see"
    readonly property bool idle: Editor.busy === "" && Editor.picture !== ""
    readonly property var layers: { try { return JSON.parse(Editor.layers) } catch (e) { return [] } }
    property bool asking: false                // leave without saving?
    property bool dirty: false
    function back() { if (dirty && !asking) { asking = true; return } stack.pop() }

    Rectangle { anchors.fill: parent; color: Theme.bg }

    Item {
        id: view
        anchors { left: parent.left; right: parent.right; top: parent.top; bottom: tools.top; bottomMargin: 10 }
        clip: true
        Item {
            id: stage                          // the screen, 558 x 1240, scaled
            readonly property real fit: Math.min(view.width / 558, view.height / 1240)
            property real zoom: 1
            width: 558; height: 1240
            transformOrigin: Item.TopLeft
            scale: fit * zoom
            function center() { zoom = 1; x = (view.width - width * fit) / 2; y = 0 }
            function hold() {
                const w = width * scale, h = height * scale
                x = w <= view.width ? (view.width - w) / 2 : Math.min(0, Math.max(view.width - w, x))
                y = h <= view.height ? 0 : Math.min(0, Math.max(view.height - h, y))
            }
            onFitChanged: center()
            Component.onCompleted: center()
            clip: true

            Image { id: back; anchors.fill: parent; source: Editor.picture; fillMode: Image.PreserveAspectCrop; asynchronous: true; cache: false }
            // editing: what stays behind, dimmed. Seeing: the lock's shade
            Rectangle {
                anchors.fill: parent
                color: page.see ? (Editor.neo ? "#73ffffff" : "#38000000") : "#a8000000"
                Behavior on color { ColorAnimation { duration: 200 } }
            }
            // the clock, as clock.rs draws it
            Item {
                visible: page.see
                x: 89; y: Editor.clock_top >= 0 ? Editor.clock_top : 330
                width: 380; height: 150
                Repeater {
                    model: 5
                    T {
                        required property int index
                        readonly property bool colon: index === 2
                        x: 23 + [0, 74, 148, 186, 260][index]
                        width: colon ? 38 : 74; height: 150
                        horizontalAlignment: Text.AlignHCenter
                        text: clock.now.charAt(index)
                        font.family: "Oswald"; font.weight: Font.Bold; font.pixelSize: 140
                        color: Editor.neo ? "#000000" : "#ffffff"
                    }
                }
                Timer { id: clock; property string now: "00:00"; interval: 1000; repeat: true; running: page.see; triggeredOnStart: true; onTriggered: now = Qt.formatTime(new Date(), "HH:mm") }
            }
            Item {
                anchors.fill: parent
                // no depth on the lock when the clock finds no place
                visible: !page.see || Editor.clock_top >= 0
                // the new one shows once loaded: no blink between strokes
                Image { id: front; anchors.fill: parent; fillMode: Image.PreserveAspectCrop; cache: false; visible: !page.see }
                // with the lock's shade on it too, as depth.rs puts it
                Image { anchors.fill: parent; fillMode: Image.PreserveAspectCrop; cache: false; visible: page.see
                        source: page.see && Editor.front !== "" ? Editor.shaded(Editor.front) : "" }
                Image {
                    id: next; anchors.fill: parent; visible: false; cache: false; asynchronous: true
                    fillMode: Image.PreserveAspectCrop
                    source: Editor.front
                    onStatusChanged: if (status === Image.Ready) { front.source = source; canvas.clear() }
                    onSourceChanged: if (source.toString() === "") front.source = ""
                }
            }
            Canvas {                           // the stroke under the finger
                id: canvas
                anchors.fill: parent
                opacity: 0.55
                property var pts: []
                function clear() { pts = []; requestPaint() }
                onPaint: {
                    const c = getContext("2d")
                    c.reset()
                    if (!pts.length) return
                    c.lineCap = c.lineJoin = "round"
                    c.lineWidth = page.radius * 2
                    c.strokeStyle = page.tool === "erase" ? "#ff6b6b" : "#00ffb7"
                    c.beginPath(); c.moveTo(pts[0].x, pts[0].y)
                    for (const p of pts) c.lineTo(p.x + 0.01, p.y)
                    c.stroke()
                }
            }
        }
        Fingers {
            id: fingers
            anchors.fill: parent
            enabled: page.idle
            readonly property bool brush: page.tool === "add" || page.tool === "erase"
            function onStage(x, y) { return Qt.point((x - stage.x) / stage.scale, (y - stage.y) / stage.scale) }
            onBegan: (x, y) => { if (brush) { canvas.pts = [onStage(x, y)]; canvas.requestPaint() } }
            onMoved: (x, y, dx, dy) => {
                if (brush) { canvas.pts.push(onStage(x, y)); canvas.requestPaint() }
                else if (stage.zoom > 1) { stage.x += dx; stage.y += dy; stage.hold() }
            }
            onEnded: (wasTap, x, y) => {
                if (brush) {
                    Editor.stroke(JSON.stringify(canvas.pts.map(p => { const f = page.fraction(p); return [f.x, f.y] })), page.radius / page.shown.width, page.tool === "add")
                    page.dirty = true
                } else if (wasTap && page.tool === "layers") {
                    const f = page.fraction(onStage(x, y))
                    if (f.x < 0 || f.y < 0 || f.x > 1 || f.y > 1) return
                    if (Editor.tap(f.x, f.y)) page.dirty = true
                    else win.toast("Aquí no encuentro una capa: usa el pincel")
                }
            }
            onCancelled: canvas.clear()
            onPinched: (f, x, y, dx, dy) => {
                const z = Math.max(1, Math.min(8, stage.zoom * f)), r = z / stage.zoom
                const nx = x - (x - stage.x) * r + dx, ny = y - (y - stage.y) * r + dy
                stage.zoom = z; stage.x = nx; stage.y = ny; stage.hold()
            }
        }
        // busy
        Rectangle {
            anchors.centerIn: parent
            visible: Editor.busy !== ""
            width: busyRow.implicitWidth + 40; height: 56; radius: 28; color: "#e61c1c1e"
            Row {
                id: busyRow
                anchors.centerIn: parent
                spacing: 12
                Sym { text: "progress_activity"; color: Theme.accent; anchors.verticalCenter: parent.verticalCenter
                      RotationAnimation on rotation { running: Editor.busy !== ""; from: 0; to: 360; duration: 900; loops: Animation.Infinite } }
                T { text: Editor.busy; anchors.verticalCenter: parent.verticalCenter }
            }
        }
    }
    // a thinner brush when seen closer, always as wide under the finger
    readonly property real radius: size.value / stage.scale
    // the picture covers the stage, centred
    readonly property size shown: {
        const w = Math.max(1, back.implicitWidth), h = Math.max(1, back.implicitHeight), s = Math.max(558 / w, 1240 / h)
        return Qt.size(w * s, h * s)
    }
    function fraction(p) { return Qt.point((p.x + (shown.width - 558) / 2) / shown.width, (p.y + (shown.height - 1240) / 2) / shown.height) }

    Column {
        id: tools
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; bottomMargin: 26 }
        spacing: 10
        // the tool's own row
        Item {
            width: parent.width; height: 48
            T {
                anchors { fill: parent; leftMargin: 20; rightMargin: 20 }
                visible: page.see || (page.tool === "layers" && !page.layers.length)
                horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; font.pixelSize: 13; color: Theme.fgDim
                text: !page.idle ? "" : !page.see ? "Toca una zona de la foto para ponerla delante de la hora"
                    : Editor.clock_top === -1 ? "Las capas tapan demasiado la hora: se vería la pantalla normal. Quita alguna o borra un poco."
                    : Editor.clock_top === -2 ? "Las capas no llegan a la hora: se vería la pantalla normal"
                    : "Así quedará la hora"
            }
            ListView {
                anchors.fill: parent
                visible: page.tool === "layers" && page.layers.length > 0
                orientation: ListView.Horizontal; leftMargin: 16; rightMargin: 16; spacing: 8
                model: page.layers
                delegate: Pill {
                    required property int index
                    required property var modelData
                    on: modelData; icon: modelData ? "flip_to_front" : "flip_to_back"; text: "Capa " + (index + 1)
                    onClicked: { Editor.toggle(index); page.dirty = true }
                }
            }
            Slider {
                id: size
                anchors { fill: parent; leftMargin: 24; rightMargin: 24 }
                visible: page.tool === "add" || page.tool === "erase"
                from: 5; to: 60; value: 22
                background: Rectangle { x: size.leftPadding; y: size.height / 2 - 3; width: size.availableWidth; height: 6; radius: 3; color: Theme.cardPress }
                handle: Rectangle { x: size.leftPadding + size.visualPosition * (size.availableWidth - width); y: (size.height - height) / 2; width: size.value * 0.5 + 16; height: width; radius: width / 2; color: Theme.accent }
            }
        }
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 8
            enabled: page.idle
            Pill { icon: "layers"; text: "Capas"; on: page.tool === "layers"; onClicked: page.tool = "layers" }
            Pill { icon: "brush"; on: page.tool === "add"; onClicked: page.tool = "add" }
            Pill { icon: "ink_eraser"; on: page.tool === "erase"; onClicked: page.tool = "erase" }
            Pill { icon: "visibility"; text: "Ver"; on: page.see; onClicked: { page.tool = "see"; stage.center() } }
            Pill { icon: "undo"; enabled: Editor.can_undo; onClicked: Editor.undo() }
        }
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 8
            Pill { icon: "arrow_back"; onClicked: page.back() }
            Pill { icon: "auto_awesome"; enabled: page.idle; onClicked: again.open() }
            Pill { text: "Guardar"; enabled: page.idle; onClicked: page.save(false) }
            Pill { text: "Guardar y poner"; on: true; enabled: page.idle; onClicked: page.save(true) }
        }
    }
    // for tests: a finger at these points of the screen (558 x 1240)
    function testFinger(pts) {
        const at = pts.map(p => [p[0] * stage.scale + stage.x, p[1] * stage.scale + stage.y])
        fingers.began(at[0][0], at[0][1])
        for (const p of at.slice(1)) fingers.moved(p[0], p[1], 0, 0)
        fingers.ended(at.length === 1, at[at.length - 1][0], at[at.length - 1][1])
    }
    function save(apply) {
        const name = Editor.save(apply)
        if (name === "") return
        dirty = false
        win.saved(apply ? "Puesto: " + name : "Guardado en Fondos: " + name)
    }

    component Sheet: Popup {
        id: sheet
        property string title: ""
        default property alias rows: list.data
        parent: page
        x: 16; width: page.width - 32; y: page.height - height - 26
        modal: true; padding: 20
        background: Rectangle { radius: 28; color: Theme.card }
        Overlay.modal: Rectangle { color: "#99000000" }
        contentItem: Column { id: list; spacing: 10; T { text: sheet.title; width: parent.width; wrapMode: Text.Wrap; font.pixelSize: 17; font.weight: Font.DemiBold; bottomPadding: 6 } }
    }
    Sheet {
        id: again
        title: "Volver a separar las capas"
        Pill { width: parent.width; color: Theme.cardPress; icon: "photo_camera"; text: "Es una foto"; onClicked: { again.close(); page.dirty = true; Editor.separate(false) } }
        Pill { width: parent.width; color: Theme.cardPress; icon: "draw"; text: "Es un dibujo"; onClicked: { again.close(); page.dirty = true; Editor.separate(true) } }
        T { width: parent.width; wrapMode: Text.Wrap; font.pixelSize: 12; color: Theme.fgDim; text: "La primera vez con dibujos descarga su modelo (176 MB). Las fotos no salen del móvil." }
    }
    Sheet {
        visible: page.asking
        title: "¿Salir sin guardar?"
        onClosed: page.asking = false
        Pill { width: parent.width; color: Theme.cardPress; text: "Salir"; onClicked: stack.pop() }
        Pill { width: parent.width; on: true; text: "Seguir editando"; onClicked: page.asking = false }
    }
}
