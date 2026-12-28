// A wallpaper: its layers (which go in front of the clock, touched up with
// the finger), the lock screen on it (clock, date, icons: LockTools.qml) and
// the part of the picture that shows there (ViewTool.qml).
import QtQuick
import QtQuick.Controls.Basic
import Fondos

Item {
    id: page
    property string tool: "layers"             // layers | add | erase | lock | view
    readonly property bool see: tool === "lock"
    readonly property bool framing: tool === "view"
    readonly property bool layering: !see && !framing
    readonly property bool moves: Editor.live !== ""      // no layers then: they would not follow it
    onMovesChanged: if (moves && layering) tool = "lock"

    property alias controls: lockTools

    // --- the lock screen's layout: null = the ordinary one -----------------
    property var style: null
    readonly property var ordinary: Editor.picture === "" ? ({ view: { x: 0.5, y: 0.5, zoom: 1 }, items: [] }) : (Editor.clock_top, JSON.parse(Editor.ordinary()))
    readonly property var layout: style || ordinary
    readonly property real shade: layout.shade === undefined || layout.shade === null ? (Editor.neo ? 0.45 : 0.22) : layout.shade
    property int chosen: -1
    readonly property var item: see && chosen >= 0 && chosen < layout.items.length ? layout.items[chosen] : null
    property var past: []
    property string lastKey: ""
    property double lastTime: 0
    Connections { target: Editor; function onPictureChanged() { page.style = Editor.style === "" ? null : JSON.parse(Editor.style); page.past = []; page.chosen = -1 } }
    // key: what is being moved; the same again at once is one step of undo
    function setStyle(s, key) {
        const now = Date.now()
        if (key === "" || key !== lastKey || now - lastTime > 900) past = past.concat([JSON.stringify(style)]).slice(-60)
        lastKey = key; lastTime = now
        style = s
        dirty = true
    }
    function changeStyle(patch, key) { setStyle(Object.assign({}, layout, patch), key) }
    function change(patch, key) {
        const i = chosen
        changeStyle({ items: layout.items.map((it, n) => n === i ? Object.assign({}, it, patch) : it) }, key === "" ? "" : i + key)
    }
    function add(json) {
        if (layout.items.length >= 24) { win.toast("No caben más"); return }
        const items = layout.items.concat([JSON.parse(json)])
        changeStyle({ items: items }, "")
        chosen = items.length - 1
    }
    function copy() { add(JSON.stringify(Object.assign({}, item, { x: Math.min(540, item.x + 30), y: Math.min(1200, item.y + 40) }))) }
    function remove() { const i = chosen; chosen = -1; changeStyle({ items: layout.items.filter((it, n) => n !== i) }, "") }
    function forget() { chosen = -1; setStyle(null, "") }
    function undoStyle() {
        if (!past.length) return
        const s = JSON.parse(past[past.length - 1])
        past = past.slice(0, -1); lastKey = ""
        if (chosen >= (s || ordinary).items.length) chosen = -1
        style = s
        dirty = true
    }
    function replay() { for (let i = 0; i < things.count; i++) things.itemAt(i).draw.restart() }
    readonly property bool idle: Editor.busy === "" && Editor.picture !== ""
    readonly property var layers: { try { return JSON.parse(Editor.layers) } catch (e) { return [] } }
    property bool asking: false                // leave without saving?
    property bool dirty: false
    property url source                        // the picture as it was chosen
    function back() { if (see && chosen >= 0) { chosen = -1; return } if (dirty && !asking) { asking = true; return } stack.pop() }

    Rectangle { anchors.fill: parent; color: Theme.bg }

    Row {
        id: modes
        anchors { top: parent.top; topMargin: 10; horizontalCenter: parent.horizontalCenter }
        spacing: 8
        enabled: page.idle
        Pill { icon: "layers"; text: "Capas"; visible: !page.moves; on: page.layering; onClicked: page.tool = "layers" }
        Pill { icon: "lock_clock"; text: "Bloqueo"; on: page.see; onClicked: { page.tool = "lock"; stage.center() } }
        Pill { icon: "crop"; text: "Encuadre"; on: page.framing; onClicked: page.tool = "view" }
    }
    ViewTool {
        anchors.fill: view
        visible: page.framing && page.idle
        enabled: visible
        view: page.layout.view
        onChanged: v => page.changeStyle({ view: v }, "view")
    }

    Item {
        id: view
        visible: !page.framing
        anchors { left: parent.left; right: parent.right; top: modes.bottom; topMargin: 10; bottom: tools.top; bottomMargin: 10 }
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

            // the picture, placed as the lock screen will (View::part)
            Item {
                id: photo
                readonly property var part: page.layout.view
                width: page.shown.width * part.zoom; height: page.shown.height * part.zoom
                x: Math.min(0, Math.max(558 - width, 279 - part.x * width))
                y: Math.min(0, Math.max(1240 - height, 620 - part.y * height))
                Image { id: back; anchors.fill: parent; source: Editor.picture; asynchronous: true; cache: false }
                Loader {                       // its animation
                    id: motion
                    anchors.fill: parent
                    active: page.moves
                    source: "LiveView.qml"
                    onLoaded: { item.file = Qt.binding(() => Editor.live); item.playing = Qt.binding(() => Qt.application.active && !page.framing) }
                }
            }
            // editing: what stays behind, dimmed. The lock: its shade
            Rectangle {
                anchors.fill: parent
                color: page.see ? (Editor.neo ? Qt.rgba(1, 1, 1, page.shade) : Qt.rgba(0, 0, 0, page.shade)) : "#a8000000"
            }
            // the lock's items, drawn by its own code: those behind the
            // picture's subject, the subject, and the rest
            Repeater {
                id: things
                model: page.see ? page.layout.items.length : 0
                Item {
                    id: thing
                    required property int index
                    readonly property var it: page.layout.items[index] || null
                    readonly property string json: it ? JSON.stringify(it) : ""
                    property alias draw: draw
                    x: it ? it.x : 0; y: it ? it.y : 0
                    z: it && it.behind ? 0 : 2
                    LockItem {
                        id: draw
                        x: Math.round(-reach_w); y: Math.round(-reach_h)
                        width: Math.ceil(reach_w) * 2; height: Math.ceil(reach_h) * 2
                    }
                    onJsonChanged: if (json !== "") draw.put(json, Editor.neo)
                    Component.onCompleted: if (json !== "") draw.put(json, Editor.neo)
                    Timer { interval: 33; repeat: true; running: page.see && Qt.application.active; onTriggered: draw.step() }
                }
            }
            Item {
                x: photo.x; y: photo.y; z: 1; width: photo.width; height: photo.height
                // the ordinary lock has no depth when the clock finds no place
                visible: !page.see || page.style !== null || Editor.clock_top >= 0
                // the new one shows once loaded: no blink between strokes
                Image { id: front; anchors.fill: parent; cache: false; visible: !page.see }
                // with the lock's shade on it too, as depth.rs puts it
                Image { anchors.fill: parent; cache: false; visible: page.see
                        source: page.see && Editor.front !== "" ? Editor.shaded(Editor.front, shadeRest.value) : "" }
                Image {
                    id: next; anchors.fill: parent; visible: false; cache: false; asynchronous: true
                    source: Editor.front
                    onStatusChanged: if (status === Image.Ready) { front.source = source; canvas.clear() }
                    onSourceChanged: if (source.toString() === "") front.source = ""
                }
                // a picture to write: only once the slider rests
                Timer { id: shadeRest; property real value: page.shade; interval: 180; onTriggered: value = page.shade }
                Connections { target: page; function onShadeChanged() { shadeRest.restart() } }
            }
            // what the lock screen has there anyway
            Item {
                anchors.fill: parent; z: 3; visible: page.see; opacity: 0.45
                readonly property color ink: Editor.neo ? "#000000" : "#ffffff"
                T { x: 16; y: 22; text: "Operador"; color: parent.ink }
                Sym { anchors.right: parent.right; anchors.rightMargin: 16; y: 18; text: "battery_full"; rotation: 90; color: parent.ink }
                Sym { x: 279 - 29; y: 929 - 35; width: 58; height: 70; text: "fingerprint"; font.pixelSize: 58; color: parent.ink }
                T { anchors.horizontalCenter: parent.horizontalCenter; y: 1160; text: "Desliza hacia arriba para desbloquear"; color: parent.ink }
                Rectangle { x: 20; y: 1172; width: 54; height: 54; radius: 27; color: "#24ffffff"; T { anchors.centerIn: parent; text: "SOS"; font.family: "Oswald"; color: parent.parent.ink } }
            }
            Rectangle { visible: page.see && fingers.snapped; z: 3; x: 278; width: 2; height: 1240; color: Theme.accent; opacity: 0.7 }
            // the one selected: drag it; the right and lower dots stretch it,
            // the corner makes it bigger
            Item {
                id: mark
                visible: !!page.item
                z: 4
                readonly property Item of: visible ? things.itemAt(page.chosen) : null
                readonly property real w: of ? Math.max(24, of.draw.box_w) : 24
                readonly property real h: of ? Math.max(24, of.draw.box_h) : 24
                x: page.item ? page.item.x : 0; y: page.item ? page.item.y : 0
                rotation: page.item ? page.item.rot : 0
                transformOrigin: Item.TopLeft
                Rectangle { x: -mark.w / 2 - 6; y: -mark.h / 2 - 6; width: mark.w + 12; height: mark.h + 12; color: "transparent"; radius: 8; border { width: 2; color: Theme.accent } }
                Repeater {
                    model: [[1, 0], [0, 1], [1, 1]]
                    Rectangle {
                        required property var modelData
                        readonly property bool big: modelData[0] && modelData[1]
                        width: big ? 28 : 20; height: width; radius: width / 2; color: Theme.accent; border { width: 3; color: "#000000" }
                        x: modelData[0] * (mark.w / 2 + 6) - width / 2; y: modelData[1] * (mark.h / 2 + 6) - height / 2
                    }
                }
            }
            Canvas {                           // the stroke under the finger
                id: canvas
                anchors.fill: parent
                z: 1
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
            // the lock's items
            property string grip: ""           // "" | move | sx | sy | size
            property bool snapped: false
            property point loose               // where it would be without the snap
            // a point of the screen, from the item's centre and along its sides
            function inside(it, p) {
                const a = -it.rot * Math.PI / 180, dx = p.x - it.x, dy = p.y - it.y
                return Qt.point(dx * Math.cos(a) - dy * Math.sin(a), dx * Math.sin(a) + dy * Math.cos(a))
            }
            function take(p) {
                const near = 30 / stage.scale
                if (page.item) {
                    const q = inside(page.item, p), hw = mark.w / 2 + 6, hh = mark.h / 2 + 6
                    // the nearest dot: on a small one they are close together
                    const dots = [["size", hw, hh], ["sx", hw, 0], ["sy", 0, hh]].map(d => [d[0], Math.hypot(q.x - d[1], q.y - d[2])]).sort((a, b) => a[1] - b[1])
                    if (dots[0][1] < near && dots[0][1] < Math.hypot(q.x, q.y)) { grip = dots[0][0]; return }
                }
                let hit = -1, least = 1e9
                for (let i = 0; i < things.count; i++) {
                    const t = things.itemAt(i), q = inside(t.it, p)
                    const w = t.draw.box_w / 2 + 14, h = t.draw.box_h / 2 + 14
                    // of several, the smallest: it would be out of reach otherwise
                    if (Math.abs(q.x) < w && Math.abs(q.y) < h && w * h <= least) { hit = i; least = w * h }
                }
                if (hit >= 0 && page.item && hit !== page.chosen) {
                    const q = inside(page.item, p)
                    if (Math.abs(q.x) < mark.w / 2 && Math.abs(q.y) < mark.h / 2) hit = page.chosen
                }
                page.chosen = hit
                grip = hit >= 0 ? "move" : ""
                if (hit >= 0) loose = Qt.point(page.item.x, page.item.y)
            }
            function pull(x, y, dx, dy) {
                const it = page.item
                if (!it || grip === "") return
                const q = inside(it, onStage(x, y)), lim = (v, a, b) => Math.max(a, Math.min(b, v))
                if (grip === "move") {
                    loose = Qt.point(lim(loose.x + dx / stage.scale, 0, 558), lim(loose.y + dy / stage.scale, 0, 1240))
                    snapped = Math.abs(loose.x - 279) < 7
                    page.change({ x: snapped ? 279 : loose.x, y: loose.y }, "move")
                } else if (grip === "sx") page.change({ sx: lim(it.sx * Math.max(8, q.x - 6) / (mark.w / 2), 0.2, 5) }, "sx")
                else if (grip === "sy") page.change({ sy: lim(it.sy * Math.max(8, q.y - 6) / (mark.h / 2), 0.2, 5) }, "sy")
                else page.change({ size: lim(it.size * Math.max(12, Math.hypot(q.x, q.y) - 8) / Math.hypot(mark.w / 2, mark.h / 2), 12, 700) }, "size")
            }
            onBegan: (x, y) => { if (page.see) take(onStage(x, y)); else if (brush) { canvas.pts = [onStage(x, y)]; canvas.requestPaint() } }
            onMoved: (x, y, dx, dy) => {
                if (page.see) { if (far >= 10) pull(x, y, dx, dy) }
                else if (brush) { canvas.pts.push(onStage(x, y)); canvas.requestPaint() }
                else if (stage.zoom > 1) { stage.x += dx; stage.y += dy; stage.hold() }
            }
            onEnded: (wasTap, x, y) => {
                grip = ""; snapped = false
                if (brush) {
                    Editor.stroke(JSON.stringify(canvas.pts.map(p => { const f = page.fraction(p); return [f.x, f.y] })), page.radius / photo.width, page.tool === "add")
                    page.dirty = true
                } else if (wasTap && page.tool === "layers") {
                    const f = page.fraction(onStage(x, y))
                    if (f.x < 0 || f.y < 0 || f.x > 1 || f.y > 1) return
                    if (Editor.tap(f.x, f.y)) page.dirty = true
                    else win.toast("Aquí no encuentro una capa: usa el pincel")
                }
            }
            onCancelled: { canvas.clear(); grip = ""; snapped = false }
            onPinched: (f, x, y, dx, dy) => {
                if (page.see) {
                    const it = page.item
                    if (it) page.change({ size: Math.max(12, Math.min(700, it.size * f)), x: Math.max(0, Math.min(558, it.x + dx / stage.scale)), y: Math.max(0, Math.min(1240, it.y + dy / stage.scale)) }, "pinch")
                    return
                }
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
    function fraction(p) { return Qt.point((p.x - photo.x) / photo.width, (p.y - photo.y) / photo.height) }

    Column {
        id: tools
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; bottomMargin: 26 }
        spacing: 10
        LockTools { id: lockTools; visible: page.see; width: parent.width; page: page }
        // the part of the picture on the screen
        Column {
            visible: page.framing
            width: parent.width; spacing: 10
            T {
                readonly property var v: page.layout.view
                readonly property real k: Math.max(1116 / Math.max(1, Editor.photo_w), 2480 / Math.max(1, Editor.photo_h)) * v.zoom
                width: parent.width; horizontalAlignment: Text.AlignHCenter; lineHeight: 1.3
                text: "Foto: " + Editor.photo_w + " × " + Editor.photo_h + " px\nSe ven " + Math.min(Editor.photo_w, Math.round(1116 / k)) + " × " + Math.min(Editor.photo_h, Math.round(2480 / k)) + " px" + (k > 1.6 ? "  ·  se verá algo borrosa" : "")
            }
            T { width: parent.width; horizontalAlignment: Text.AlignHCenter; font.pixelSize: 12; color: Theme.fgDim
                text: "Solo cambia la pantalla de bloqueo. La foto queda entera." }
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 8
                Pill { icon: "center_focus_strong"; text: "Centrar"; onClicked: page.changeStyle({ view: { x: 0.5, y: 0.5, zoom: 1 } }, "") }
                Pill { icon: "crop"; text: "Recortar una copia"; onClicked: win.frame(page.moves ? Editor.live : page.source) }
                Pill { icon: "undo"; enabled: page.past.length > 0; onClicked: page.undoStyle() }
            }
        }
        // the layers' own row
        Item {
            visible: page.layering
            width: parent.width; height: 48
            T {
                anchors { fill: parent; leftMargin: 20; rightMargin: 20 }
                visible: page.tool === "layers" && !page.layers.length
                horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; font.pixelSize: 13; color: Theme.fgDim
                text: page.idle ? "Toca una zona de la foto para ponerla delante de la hora" : ""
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
            visible: page.layering
            Pill { icon: "touch_app"; text: "Tocar"; on: page.tool === "layers"; onClicked: page.tool = "layers" }
            Pill { icon: "brush"; on: page.tool === "add"; onClicked: page.tool = "add" }
            Pill { icon: "ink_eraser"; on: page.tool === "erase"; onClicked: page.tool = "erase" }
            Pill { icon: "auto_awesome"; onClicked: again.open() }
            Pill { icon: "undo"; enabled: Editor.can_undo; onClicked: Editor.undo() }
        }
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 8
            Pill { icon: "arrow_back"; onClicked: page.back() }
            Pill { visible: page.see; icon: "undo"; enabled: page.past.length > 0; onClicked: page.undoStyle() }
            Pill { text: "Guardar"; enabled: page.idle; onClicked: page.save("") }
            Pill { text: "Guardar y poner…"; on: true; enabled: page.idle; onClicked: where.open() }
        }
    }
    // for tests: a finger at these points of the screen (558 x 1240)
    function testFinger(pts) {
        const at = pts.map(p => [p[0] * stage.scale + stage.x, p[1] * stage.scale + stage.y])
        fingers.began(at[0][0], at[0][1])
        for (let i = 1; i < at.length; i++) { fingers.far = 99; fingers.moved(at[i][0], at[i][1], at[i][0] - at[i - 1][0], at[i][1] - at[i - 1][1]) }
        fingers.ended(at.length === 1, at[at.length - 1][0], at[at.length - 1][1])
    }
    WhereSheet { id: where; onChosen: place => page.save(place) }
    function save(place) {       // "" = only saves it
        const name = Editor.save(place, style ? JSON.stringify(style) : "")
        if (name === "") return
        dirty = false
        win.saved(place !== "" ? "Puesto " + win.placeNames[place] : "Guardado en Fondos: " + name)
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
