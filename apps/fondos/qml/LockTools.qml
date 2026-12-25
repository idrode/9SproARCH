// The lock screen's items: what can be done with the one selected, a page
// of controls for each thing. The items are nx769j-scene's (style.rs).
import QtQuick
import QtQuick.Controls.Basic
import Fondos

Item {
    id: root
    property var page                          // EditPage: item, change(), ...
    readonly property var item: page.item
    readonly property bool icon: !!item && item.kind === "icon"
    property string tab: "size"
    height: 236

    readonly property var moves: [
        ["glitch", "Interferencia"], ["decode", "Descifrar"], ["trace", "Trazo"], ["neon", "Neón"], ["shine", "Destello"],
        ["tint", "Cambio de color"], ["breathe", "Respirar"], ["pulse", "Latido"], ["float", "Flotar"], ["wave", "Ola"],
        ["swing", "Balanceo"], ["spin", "Girar"], ["flip", "Voltear"]]
    readonly property var colors: ["", "#ffffff", "#000000", "#00ffb7", "#00ffff", "#3d8bff", "#a66bff", "#ff00c8", "#ff4040", "#ff9d2e", "#ffe14d", "#8dff4d"]
    property string move: ""                   // the movement whose controls show
    readonly property var fx: item ? item.fx.find(f => f.kind === move) || null : null
    onItemChanged: {
        if (!item) return
        if (icon && tab === "font" || !icon && tab === "icon") tab = "size"
        if (!item.fx.some(f => f.kind === move)) move = item.fx.length ? item.fx[item.fx.length - 1].kind : ""
    }
    function setFx(patch) { page.change({ fx: item.fx.map(f => f.kind === move ? Object.assign({}, f, patch) : f) }, "fx" + move + Object.keys(patch)[0]) }
    function toggleMove(kind) {
        if (item.fx.some(f => f.kind === kind)) {
            // the first tap shows its controls, the next one takes it away
            if (move !== kind) { move = kind; return }
            page.change({ fx: item.fx.filter(f => f.kind !== kind) }, "")
        } else if (item.fx.length >= 5) win.toast("Cinco animaciones a la vez es el máximo")
        else {
            move = kind
            page.change({ fx: item.fx.concat([{ kind: kind, speed: 1, force: 1, rest: ["float", "spin", "breathe", "wave", "swing", "tint"].indexOf(kind) >= 0 ? 0 : 3 }]) }, "")
        }
    }
    function pick(second) {
        const p = stack.push(iconPage)
        p.chosen.connect(g => {
            if (!second) { page.change({ text: g }, ""); return }
            const patch = { text2: g }
            // these are the two that turn it into the other
            if (!item.fx.some(f => f.kind === "glitch" || f.kind === "flip")) { patch.fx = item.fx.concat([{ kind: "glitch", speed: 1, force: 1, rest: 3 }]).slice(-5); move = "glitch" }
            page.change(patch, "")
        })
    }
    function add(kind) {
        if (kind !== "icon") { page.add(Editor.new_item(kind, "")); return }
        const p = stack.push(iconPage)
        p.chosen.connect(g => { page.add(Editor.new_item("icon", g)); tab = "fx" })
    }
    Component { id: iconPage; IconPage {} }

    // nothing selected: the screen as a whole
    Column {
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; bottomMargin: 8 }
        visible: !root.item
        spacing: 8
        T {
            width: parent.width; horizontalAlignment: Text.AlignHCenter; font.pixelSize: 13; color: Theme.fgDim
            text: "Toca la hora, la fecha o un icono para cambiarlo"
        }
        Bar {
            label: "Oscurecer"; from: 0; to: 0.9; normal: Editor.neo ? 0.45 : 0.22; value: root.page.shade
            show: v => Math.round(v * 100) + " %"
            onMoved: v => root.page.changeStyle({ shade: v }, "shade")
        }
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 8
            Pill { icon: "add"; text: "Icono"; on: true; onClicked: root.add("icon") }
            Pill { icon: "add"; text: "Hora"; onClicked: root.add("clock") }
            Pill { icon: "add"; text: "Fecha"; onClicked: root.add("date") }
            Pill { icon: "replay"; onClicked: root.page.replay() }
        }
        Pill {
            anchors.horizontalCenter: parent.horizontalCenter
            icon: "restart_alt"; text: "Volver a la pantalla normal"; enabled: root.page.style !== null
            onClicked: root.page.forget()
        }
    }

    // what can be done with the item
    Row {
        id: tabs
        visible: !!root.item
        anchors { bottom: parent.bottom; bottomMargin: 4; horizontalCenter: parent.horizontalCenter }
        spacing: 6
        Repeater {
            model: [["size", "straighten"], ["font", "font_download"], ["icon", "interests"], ["color", "palette"], ["fx", "animation"]]
            Pill {
                required property var modelData
                visible: modelData[0] === "font" ? !root.icon : modelData[0] === "icon" ? root.icon : true
                icon: modelData[1]; on: root.tab === modelData[0]
                onClicked: root.tab = modelData[0]
            }
        }
        Item { width: 6; height: 1 }
        // behind the subject or in front of it
        Pill { icon: root.item && root.item.behind ? "flip_to_back" : "flip_to_front"
               onClicked: { root.page.change({ behind: !root.item.behind }, ""); win.toast(root.item.behind ? "Detrás del sujeto de la foto" : "Delante de todo") } }
        Pill { icon: "content_copy"; onClicked: root.page.copy() }
        Pill { icon: "delete"; onClicked: root.page.remove() }
    }
    Flickable {
        id: flick
        visible: !!root.item
        anchors { left: parent.left; right: parent.right; top: parent.top; bottom: tabs.top; bottomMargin: 8 }
        contentHeight: pageLoader.item ? pageLoader.item.implicitHeight : 0
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar { policy: flick.contentHeight > flick.height ? ScrollBar.AlwaysOn : ScrollBar.AlwaysOff }
        Loader {
            id: pageLoader
            width: parent.width
            sourceComponent: !root.item ? null : ({ size: sizes, font: fonts, icon: icons, color: paints, fx: effects })[root.tab]
            onSourceComponentChanged: flick.contentY = 0
        }
    }

    component Chips: ListView {
        width: parent ? parent.width : 0; height: 48
        orientation: ListView.Horizontal; leftMargin: 16; rightMargin: 16; spacing: 8
    }

    Component {
        id: sizes
        Column {
            Bar { label: "Tamaño"; from: 12; to: root.icon ? 420 : root.item.kind === "date" ? 160 : 420; value: root.item.size; onMoved: v => root.page.change({ size: v }, "size") }
            Bar { label: "Ancho"; from: 0.3; to: 3; normal: 1; value: root.item.sx; show: v => Math.round(v * 100) + " %"; onMoved: v => root.page.change({ sx: v }, "sx") }
            Bar { label: "Alto"; from: 0.3; to: 5; normal: 1; value: root.item.sy; show: v => Math.round(v * 100) + " %"; onMoved: v => root.page.change({ sy: v }, "sy") }
            Bar { visible: !root.icon; label: "Separación"; from: -40; to: 80; normal: 0; value: root.item.gap; onMoved: v => root.page.change({ gap: v }, "gap") }
            Bar { label: "Giro"; from: -180; to: 180; normal: 0; value: root.item.rot; show: v => Math.round(v) + "°"
                  onMoved: v => root.page.change({ rot: Math.abs(v) < 4 ? 0 : v }, "rot") }
        }
    }
    Component {
        id: fonts
        Column {
            spacing: 6
            Chips {
                height: 66
                model: JSON.parse(Editor.fonts())
                delegate: Rectangle {
                    id: card
                    required property string modelData
                    readonly property bool on: root.item.font === modelData
                    width: Math.max(104, sample.implicitWidth + 28); height: 64; radius: 18
                    color: on ? Theme.accent : Theme.card
                    T { id: sample; anchors.horizontalCenter: parent.horizontalCenter; y: 6; height: 34; text: root.item.kind === "clock" ? "12:34" : "24 dic"
                        font.family: card.modelData; font.pixelSize: 24; font.weight: Math.min(900, root.item.weight); color: card.on ? Theme.accentInk : Theme.fg }
                    T { anchors.horizontalCenter: parent.horizontalCenter; y: 42; height: 16; width: parent.width - 12; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
                        text: card.modelData; font.pixelSize: 10; color: card.on ? Theme.accentInk : Theme.fgDim }
                    MouseArea { anchors.fill: parent; onClicked: root.page.change({ font: card.modelData }, "") }
                }
                Component.onCompleted: positionViewAtIndex(Math.max(0, model.indexOf(root.item.font)), ListView.Center)
            }
            Bar { label: "Grosor"; from: 100; to: 900; value: root.item.weight; onMoved: v => { const w = Math.round(v / 100) * 100; if (w !== root.item.weight) root.page.change({ weight: w }, "weight") } }
            Chips {
                model: root.item.kind === "clock" ? [["24", "17:05"], ["12", "5:05"], ["stack", "Dos líneas"], ["stack12", "Dos líneas, 12 h"]]
                     : [["long", "jueves, 24 de diciembre"], ["short", "jue 24 dic"], ["day", "jueves"], ["number", "24"], ["numbers", "24/12"], ["caps", "MAYÚSCULAS"]]
                delegate: Pill {
                    required property var modelData
                    text: modelData[1]
                    on: modelData[0] === "caps" ? root.item.caps : root.item.format === modelData[0]
                    onClicked: root.page.change(modelData[0] === "caps" ? { caps: !root.item.caps } : { format: modelData[0] }, "")
                }
            }
        }
    }
    Component {
        id: icons
        Column {
            spacing: 10
            topPadding: 8
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 14
                Repeater {
                    model: 2
                    Rectangle {
                        id: slot
                        required property int index
                        readonly property string glyph: index ? root.item.text2 : root.item.text
                        width: 200; height: 104; radius: 22; color: Theme.card
                        T { anchors.horizontalCenter: parent.horizontalCenter; y: 8; height: 60; text: slot.glyph === "" ? "+" : slot.glyph; font.family: "CaskaydiaCove NF"; font.pixelSize: 46; color: slot.glyph === "" ? Theme.fgFaint : Theme.fg }
                        T { anchors.horizontalCenter: parent.horizontalCenter; y: 72; height: 22; text: slot.index ? "Se convierte en" : "Icono"; font.pixelSize: 12; color: Theme.fgDim }
                        MouseArea { anchors.fill: parent; onClicked: root.pick(slot.index === 1) }
                        Pill { visible: slot.index === 1 && slot.glyph !== ""; anchors { right: parent.right; top: parent.top; margins: 4 } implicitHeight: 40; implicitWidth: 40; color: "transparent"; icon: "close"; onClicked: root.page.change({ text2: "" }, "") }
                    }
                }
            }
            T { width: parent.width; horizontalAlignment: Text.AlignHCenter; font.pixelSize: 12; color: Theme.fgDim; text: "Cambia de uno a otro con Interferencia o con Voltear" }
        }
    }
    Component {
        id: paints
        Column {
            id: pc
            property bool second: false        // the colour being chosen
            readonly property string key: second ? "color2" : "color"
            readonly property string now: root.item[key]
            readonly property color real: now !== "" ? now : second ? (Editor.neo ? "#00ffff" : "#00ffb7") : (Editor.neo ? "#000000" : "#ffffff")
            function put(c, u) { const p = {}; p[key] = c.toString(); root.page.change(p, u) }
            spacing: 6
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 8
                Pill { text: "Color"; on: !pc.second; onClicked: pc.second = false }
                Pill { text: "Color de los efectos"; on: pc.second; onClicked: pc.second = true }
            }
            Chips {
                model: root.colors
                delegate: Rectangle {
                    id: dot
                    required property string modelData
                    width: modelData === "" ? 72 : 46; height: 46; radius: 23
                    color: modelData === "" ? Theme.card : modelData
                    border { width: pc.now === modelData ? 3 : 1; color: pc.now === modelData ? Theme.accent : "#40ffffff" }
                    T { anchors.centerIn: parent; visible: dot.modelData === ""; text: "Tema"; font.pixelSize: 13 }
                    MouseArea { anchors.fill: parent; onClicked: pc.put(dot.modelData, "") }
                }
            }
            Bar { label: "Tono"; value: Math.max(0, pc.real.hsvHue); paint: k => Qt.hsva(k, 1, 1, 1); show: v => ""
                  onMoved: v => pc.put(Qt.hsva(Math.min(0.999, v), pc.real.hsvSaturation < 0.1 ? 1 : pc.real.hsvSaturation, pc.real.hsvValue < 0.1 ? 1 : pc.real.hsvValue, 1), "hue") }
            Bar { label: "Viveza"; value: pc.real.hsvSaturation; show: v => Math.round(v * 100) + " %"
                  onMoved: v => pc.put(Qt.hsva(Math.max(0, pc.real.hsvHue), Math.max(0.01, v), pc.real.hsvValue, 1), "sat") }
            Bar { label: "Opacidad"; from: 0.05; normal: 1; value: root.item.alpha; show: v => Math.round(v * 100) + " %"; onMoved: v => root.page.change({ alpha: v }, "alpha") }
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 8
                Repeater {
                    model: [["solid", "Relleno"], ["line", "Solo borde"], ["glow", "Resplandor"]]
                    Pill { required property var modelData; text: modelData[1]; on: root.item.fill === modelData[0]; onClicked: root.page.change({ fill: modelData[0] }, "") }
                }
            }
            Bar { visible: root.item.fill === "line"; label: "Borde"; from: 0.3; to: 5; normal: 1; value: root.item.line; show: v => v.toFixed(1); onMoved: v => root.page.change({ line: v }, "line") }
        }
    }
    Component {
        id: effects
        Column {
            spacing: 4
            Chips {
                id: list
                model: root.moves.filter(m => m[0] !== "decode" || !root.icon).filter(m => m[0] !== "wave" || !root.icon)
                delegate: Pill {
                    required property var modelData
                    readonly property bool has: root.item.fx.some(f => f.kind === modelData[0])
                    text: modelData[1]; icon: has ? "check" : ""; on: has && root.move === modelData[0]
                    border { width: has && !on ? 2 : 0; color: Theme.accent }
                    onClicked: root.toggleMove(modelData[0])
                }
            }
            T {
                visible: !root.fx; width: parent.width; height: 60; horizontalAlignment: Text.AlignHCenter
                font.pixelSize: 13; color: Theme.fgDim; text: "Elige una o varias: se mezclan entre sí"
            }
            Column {
                visible: !!root.fx
                width: parent.width
                Bar { label: "Velocidad"; from: 0.2; to: 4; normal: 1; value: root.fx ? root.fx.speed : 1; show: v => "×" + v.toFixed(1); onMoved: v => root.setFx({ speed: v }) }
                Bar { label: "Fuerza"; from: 0; to: 2.5; normal: 1; enabled: ["trace", "shine", "spin", "flip"].indexOf(root.move) < 0; opacity: enabled ? 1 : 0.35
                      value: root.fx ? root.fx.force : 1; show: v => Math.round(v * 100) + " %"; onMoved: v => root.setFx({ force: v }) }
                Bar { label: "Pausa"; from: 0; to: 15; value: root.fx ? root.fx.rest : 0; show: v => v < 0.1 ? "sin" : v.toFixed(1) + " s"; onMoved: v => root.setFx({ rest: v < 0.1 ? 0 : v }) }
            }
        }
    }
}
