// Hyprland menu of the quick settings (QuickPanel.qml): a tap on the
// Hyprland button grows it into this panel (the Wi-Fi panel's spring).
//
// In the style of Dank Material Shell's settings window when it is narrow
// (https://github.com/AvengeMedia/DankMaterialShell, MIT; its look and
// sizes, drawn again here): Material 3 expressive, tonal surfaces, lists of
// rows joined in groups. A home page with the categories (round icon, title,
// hint) and a page for each. The white arrow at the bottom goes back. Its colours: neutral
// greys, white buttons, the shell's mint for sliders and switches; Roboto.
//
// Options apply at once and are kept (HyprSettings.qml). The quick settings
// hide the windows behind a still picture, so the pages about their looks
// begin with a small preview.
import QtQuick
import QtQuick.Effects
import QtQuick.Layouts

Item {
    id: hp
    readonly property Item boxItem: box
    readonly property rect goal: Qt.rect(toX, toY, toW, Math.min(toBottom - 8, targetH))     // where it ends up
    anchors.fill: parent

    // where it ends up (set by QuickPanel): left edge, width, lower side (the
    // last row: it grows upwards, as GrowPanel.qml) and how high it may reach
    property real toX: 0
    property real toW: 300
    property real toBottom: 600
    property real topLimit: 80
    // the "tarjeta" theme: it hangs from toY downwards, square, eased with a bounce
    property bool square: false
    property real toY: 80
    property real corner: 6
    function rad(n) { return square ? Theme.glass ? Math.min(n, 18) : Math.min(n, 6) : Theme.r(n) }

    // ── the style ───────────────────────────────────────────────────────
    QtObject {
        id: m3
        readonly property color primary:       Theme.qsMint
        readonly property color primaryInk:     "#000000"
        readonly property color secondary:     Theme.win("#2effffff", Theme.pick("#3a3a3c", "#ffffff"))    // unselected buttons, slider tracks
        readonly property color secondaryInk:   Theme.win("#ffffff", Theme.pick("#ffffff", "#000000"))
        readonly property color surface:       Theme.win("#f2000000", Theme.pick("#0c0c0d", Theme.qsPanel))
        readonly property color row:           Theme.win("#1fffffff", Theme.pick("#1c1c1e", "#ffffff"))
        readonly property color rowPressed:    Theme.win("#47ffffff", Theme.pick("#2c2c2e", Theme.mint))
        readonly property color track:         Theme.win("#33ffffff", Theme.pick("#2c2c2e", "#ffffff"))    // a switch that is off
        readonly property color text:          Theme.win("#ffffff", Theme.pick("#ffffff", "#000000"))
        readonly property color textDim:       Theme.win("#b4b4ba", Theme.pick("#a6a6ab", Theme.qsMuted))
        readonly property color outline:       Theme.win("#8e8e93", Theme.pick("#8e8e93", "#000000"))
        readonly property color badge:         Theme.win("#2effffff", Theme.pick("#3a3a3c", Theme.qsAction))      // round icons
        readonly property color slide:         Theme.win("#00ffb7", Theme.pick(Theme.qsMint, Theme.qsAccent))
        readonly property color primaryText:   Theme.qsMintText
        readonly property int outer: hp.rad(16)     // corners of a group, and between its rows
        readonly property int inner: hp.rad(4)
        readonly property int gap: Theme.pick(2, -3)      // neo: the rows share their black line
        readonly property var spatial: [0.42, 1.67, 0.21, 0.9, 1, 1]     // a little bounce
        readonly property var effects: [0.34, 0.8, 0.34, 1, 1, 1]
        readonly property string font: Theme.font
    }
    component Spatial: NumberAnimation { duration: 350; easing.type: Easing.BezierSpline; easing.bezierCurve: m3.spatial }
    component Fade: ColorAnimation { duration: 200; easing.type: Easing.BezierSpline; easing.bezierCurve: m3.effects }

    // ── the pages ───────────────────────────────────────────────────────
    readonly property var pages: [
        { icon: "palette",       title: "Tema",            hint: "Negro o neobrutalista",             page: themePage },
        { icon: "view_column",   title: "Ventanas",        hint: "Distribución, espacios y esquinas", page: windowsPage },
        { icon: "border_style",  title: "Borde",           hint: "Grosor y color",                    page: borderPage },
        { icon: "animation",     title: "Efectos",         hint: "Animaciones, desenfoque, opacidad", page: effectsPage },
        { icon: "overview_key",  title: "Vista general",   hint: "Tamaño, espacio y fondo",           page: overviewPage },
        { icon: "smartphone",    title: "Pantalla",        hint: "Frecuencia de refresco",            page: screenPage },
        { icon: "keyboard",      title: "Teclado y ratón", hint: "Los que conectes por USB o Bluetooth", page: inputPage },
    ]
    property int current: 0         // the page shown, or the last one
    property bool onPage: false
    property real pageT: onPage ? 1 : 0     // 0 home .. 1 page (Material's shared axis)
    Behavior on pageT { enabled: hp.isOpen; NumberAnimation { duration: 320; easing.type: Easing.BezierSpline
                                                              easing.bezierCurve: [0.2, 0, 0, 1, 1, 1] } }
    function showPage(i) { current = i; pageFlick.contentY = 0; armed = false; editing = ""; onPage = true }
    // the arrow at the bottom and the back gesture
    function back() { if (onPage) onPage = false; else close() }

    // ── open / close: t 0 (the button) .. 1 (the panel) ─────────────────
    property real t: 0
    property bool isOpen: false
    readonly property bool shown: t > 0.001
    property rect from: Qt.rect(0, 0, 0, 0)
    property real fromRadius: 20
    property color fromColor: Theme.qsWhite
    property bool armed: false      // "Restablecer" waiting for the second tap
    Timer { id: disarm; interval: 3000; onTriggered: hp.armed = false }

    function openFrom(tile) {
        from = tile.mapToItem(hp, 0, 0, tile.width, tile.height)
        fromRadius = tile.radius
        fromColor = tile.bg
        armed = false
        onPage = false
        editing = ""
        homeFlick.contentY = 0
        isOpen = true
        HyprSettings.refresh()
        closeAnim.stop(); (square ? openEase : openAnim).restart()
    }
    function close() {
        if (!isOpen) return
        isOpen = false
        openAnim.stop(); openEase.stop(); closeAnim.restart()
    }
    function dismiss() {          // the quick settings closed: at once
        isOpen = false
        openAnim.stop(); openEase.stop(); closeAnim.stop(); t = 0
    }
    SpringAnimation { id: openAnim; target: hp; property: "t"; to: 1
                      spring: 3.2; damping: 0.3; mass: 1; epsilon: 0.002 }
    NumberAnimation { id: closeAnim; target: hp; property: "t"; to: 0
                      duration: hp.square ? 420 : Theme.animShrink
                      easing.type: hp.square ? Easing.InBack : Easing.OutCubic
                      easing.overshoot: 1.2 }
    NumberAnimation { id: openEase; target: hp; property: "t"; to: 1
                      duration: 420; easing.type: Easing.OutBack; easing.overshoot: 1.2 }

    // border colours, aarrggbb; the first is Hyprland's default, the last none
    readonly property var activeBorders: [["ee33ccff", "ee00ff99"], ["ff00ffb7"], ["ffffffff"], ["ff000000"]]
    readonly property var inactiveBorders: [["aa595959"], ["ff00ffb7"], ["ffffffff"], ["ff000000"]]
    readonly property var noBorder: ["00000000"]
    property string editing: ""     // the border option whose hex keypad is open
    // the colours in use, without the angle (Hyprland drops leading zeros)
    function borderOf(option) {
        return String(HyprSettings.values[option] ?? "").split(" ")
            .filter(c => /^[0-9a-f]{1,8}$/i.test(c)).map(c => c.toLowerCase().padStart(8, "0"))
    }

    // ── drawing ─────────────────────────────────────────────────────────
    visible: shown

    // a tap outside closes this panel only (back to the quick settings)
    MouseArea { anchors.fill: parent; enabled: hp.shown; onClicked: hp.close() }
    Rectangle { anchors.fill: parent; color: "#000000"; opacity: hp.square ? 0 : 0.45 * hp.e }

    readonly property real e: Math.max(0, Math.min(1, t))   // no overshoot for colours / fades
    readonly property real maxH: toBottom - topLimit
    // as tall as the home page, or as the open one; they scroll past maxH
    readonly property real pad: 16
    readonly property real frameH: topBar.height + bottomBar.height + 2 * pad + 24
    readonly property real homeH: home.implicitHeight + frameH
    readonly property real pageH: pageLoader.implicitHeight + frameH
    readonly property real targetH: Math.min(maxH, homeH + (pageH - homeH) * pageT)

    Item {
        id: box
        x: hp.from.x + (hp.toX - hp.from.x) * hp.e
        y: hp.square ? hp.from.y + (hp.toY - hp.from.y) * hp.t : hp.toBottom - height       // the bounce goes up only
        width: hp.from.width + (hp.toW - hp.from.width) * hp.e
        height: Math.min(hp.toBottom - 8, Math.max(8, hp.from.height + (hp.targetH - hp.from.height) * hp.t))
        readonly property real radius: hp.square ? hp.corner : hp.fromRadius + (Theme.r(32) - hp.fromRadius) * hp.e

        HardShadow { off: 6; opacity: hp.e }
        RectangularShadow {
            visible: !Theme.neo && !hp.square
            anchors.fill: bg
            radius: box.radius
            blur: 24
            offset: Qt.vector2d(0, 6)
            color: Theme.qsShadow
            opacity: hp.e
        }
        Rectangle { id: bg; GlassEdge {} anchors.fill: parent; radius: box.radius; color: hp.square ? "#f2000000" : m3.surface
                    border { width: hp.square ? 1 : Theme.line(1); color: hp.square ? "transparent" : Theme.edge("#333333") } }
        Rectangle {             // the button's own colour, fading out as it grows
            anchors.fill: parent
            radius: box.radius
            color: hp.fromColor
            opacity: 1 - Math.min(1, hp.e * 2.2)
        }
        // block taps from reaching the dim layer below
        MouseArea { anchors.fill: parent }

        Item {
            id: content
            anchors.fill: parent
            clip: true
            opacity: Math.max(0, Math.min(1, (hp.e - 0.35) / 0.65))
            readonly property real topY: hp.square ? 0 : height - hp.targetH      // it stays put while the panel uncovers it
            readonly property real innerW: hp.toW - 2 * hp.pad
            readonly property real midY: topBar.y + topBar.height + 12
            readonly property real midH: Math.max(0, hp.targetH - hp.frameH)

            // ── title ───────────────────────────────────────────────────
            Item {
                id: topBar
                x: hp.pad; y: content.topY + hp.pad
                width: content.innerW; height: 48

                Rectangle {
                    id: lead
                    width: 44; height: 44; radius: hp.rad(22)
                    anchors.verticalCenter: parent.verticalCenter
                    color: m3.badge
                    border { width: Theme.line(0); color: Theme.ink }
                    BarGlyph {
                        anchors.centerIn: parent
                        text: "\u{F359}"; font.pixelSize: 25; color: m3.text
                    }
                }
                Item {
                    anchors { left: lead.right; leftMargin: 14; right: parent.right; top: parent.top; bottom: parent.bottom }
                    Title { text: "Hyprland"; x: -24 * hp.pageT; opacity: 1 - Math.min(1, hp.pageT * 2) }
                    Title { text: hp.pages[hp.current].title; x: 24 * (1 - hp.pageT); opacity: Math.max(0, hp.pageT * 2 - 1) }
                }
            }

            // ── home: the categories ────────────────────────────────────
            Flickable {
                id: homeFlick
                x: hp.pad - 30 * hp.pageT; y: content.midY
                width: content.innerW; height: content.midH
                opacity: 1 - Math.min(1, hp.pageT * 2)
                visible: opacity > 0
                enabled: !hp.onPage
                contentHeight: home.implicitHeight
                interactive: contentHeight > height + 1
                boundsBehavior: Flickable.StopAtBounds
                clip: true
                Group {
                    id: home
                    width: homeFlick.width
                    Repeater {
                        model: hp.pages
                        delegate: NavRow {
                            required property var modelData
                            required property int index
                            icon: modelData.icon; title: modelData.title; hint: modelData.hint
                            onClicked: hp.showPage(index)
                        }
                    }
                }
            }

            // ── the open category ───────────────────────────────────────
            Flickable {
                id: pageFlick
                x: hp.pad + 30 * (1 - hp.pageT); y: content.midY
                width: content.innerW; height: content.midH
                opacity: Math.max(0, hp.pageT * 2 - 1)
                visible: opacity > 0
                enabled: hp.onPage
                contentHeight: pageLoader.implicitHeight
                interactive: contentHeight > height + 1
                boundsBehavior: Flickable.StopAtBounds
                clip: true
                Loader {
                    id: pageLoader
                    width: pageFlick.width
                    sourceComponent: hp.pages[hp.current].page
                }
            }

            // ── bottom ──────────────────────────────────────────────────
            RowLayout {
                id: bottomBar
                x: hp.pad; y: content.height - hp.pad - height
                width: content.innerW; height: 52
                spacing: 8
                PillButton {
                    icon: "restart_alt"
                    label: hp.armed ? "¿Seguro?" : "Restablecer"
                    filled: hp.armed
                    enabled: HyprSettings.changed
                    onClicked: {
                        if (!hp.armed) { hp.armed = true; disarm.restart(); return }
                        hp.armed = false
                        HyprSettings.reset()
                    }
                }
                PillButton { icon: "arrow_back"; white: true; onClicked: hp.back() }     // page -> menu -> quick settings
            }
        }
    }

    // ── what is on each page ────────────────────────────────────────────
    component Page: ColumnLayout { width: parent ? parent.width : 0; spacing: 0 }

    Component { id: themePage; Page {
        spacing: 14
        ThemeChoice { key: "negro"; title: "Negro"; hint: "Negro OLED, esquinas redondas y menta" }
        ThemeChoice { key: "neo"; title: "Neobrutalista"; hint: "Esquinas cuadradas, sombras duras, cian, blanco y negro" }
        ThemeChoice { key: "tarjeta"; title: "Tarjetas"; hint: "Negro, con el panel rápido nuevo (en pruebas)" }
        Item { implicitHeight: 1 }
    } }
    Component { id: windowsPage; Page {
        Preview {}
        Section { text: "Distribución" }
        Group {
            ChoiceRow {
                title: "Colocación de las ventanas"
                option: "general.layout"
                choices: [{ v: "scrolling", t: "Columnas" }, { v: "dwindle", t: "Mosaico" }, { v: "master", t: "Maestra" }]
            }
            SliderRow {
                visible: HyprSettings.values["general.layout"] === "scrolling"
                title: "Ancho de columna"; option: "scrolling.column_width"
                min: 0.3; max: 1; step: 0.05; percent: true
            }
        }
        Section { text: "Espacio y forma" }
        Group {
            SliderRow { title: "Entre ventanas"; option: "general.gaps_in"; max: 20; unit: "px" }
            SliderRow { title: "Hasta el borde de la pantalla"; option: "general.gaps_out"; max: 40; unit: "px" }
            SliderRow { title: "Radio de las esquinas"; option: "decoration.rounding"; max: 50; unit: "px" }
        }
    } }
    Component { id: borderPage; Page {
        Preview {}
        Section { text: "Borde" }
        Group {
            SliderRow { title: "Grosor"; option: "general.border_size"; max: 8; unit: "px" }
            SwatchRow { title: "Color de la ventana activa"; option: "general.col.active_border"; presets: hp.activeBorders }
            SwatchRow { title: "Color de las inactivas"; option: "general.col.inactive_border"; presets: hp.inactiveBorders }
        }
    } }
    Component { id: effectsPage; Page {
        Preview {}
        Section { text: "Movimiento y profundidad" }
        Group {
            SwitchRow { title: "Animaciones"; hint: "Al abrir, cerrar y cambiar de ventana"; option: "animations.enabled" }
            SwitchRow { title: "Sombras"; hint: "Alrededor de las ventanas"; option: "decoration.shadow.enabled" }
        }
        Section { text: "Desenfoque" }
        Group {
            SwitchRow { id: blurRow; title: "Desenfoque"; hint: "Detrás de lo transparente"; option: "decoration.blur.enabled" }
            SliderRow { visible: blurRow.on; title: "Radio"; option: "decoration.blur.size"; min: 1; max: 12; unit: "px" }
            SliderRow { visible: blurRow.on; title: "Pasadas"; option: "decoration.blur.passes"; min: 1; max: 4 }
        }
        Section { text: "Opacidad" }
        Group {
            SliderRow { title: "Ventana activa"; option: "decoration.active_opacity"; min: 0.5; max: 1; step: 0.05; percent: true }
            SliderRow { title: "Las demás"; option: "decoration.inactive_opacity"; min: 0.5; max: 1; step: 0.05; percent: true }
        }
    } }
    Component { id: overviewPage; Page {
        Group {
            SliderRow { title: "Tamaño"; option: "plugin.scrolloverview.scale"; min: 0.3; max: 0.8; step: 0.05; percent: true }
            SliderRow { title: "Espacio entre escritorios"; option: "plugin.scrolloverview.workspace_gap"; max: 150; step: 5; unit: "px" }
            SwitchRow { title: "Fondo desenfocado"; option: "plugin.scrolloverview.blur" }
        }
    } }
    Component { id: screenPage; Page {
        Group {
            ChoiceRow {
                title: "Frecuencia de refresco"; hint: "Más fluida, o más batería"
                option: "hz"
                choices: [{ v: 60, t: "60 Hz" }, { v: 90, t: "90 Hz" }, { v: 120, t: "120 Hz" }]
            }
        }
    } }
    Component { id: inputPage; Page {
        Section { text: "Teclado" }
        Group {
            ChoiceRow { title: "Distribución de teclas"; option: "input.kb_layout"; choices: [{ v: "us", t: "Inglés" }, { v: "es", t: "Español" }] }
        }
        Section { text: "Puntero" }
        Group {
            SliderRow { title: "Velocidad"; option: "input.sensitivity"; min: -1; max: 1; step: 0.1 }
            SwitchRow { title: "Desplazamiento natural"; hint: "El contenido sigue a los dedos en el touchpad"; option: "input.touchpad.natural_scroll" }
        }
    } }

    // ── pieces ──────────────────────────────────────────────────────────
    component Title: Text {
        anchors.verticalCenter: parent.verticalCenter
        color: m3.text
        font { family: m3.font; pixelSize: 22; weight: Font.Medium }
    }
    component Section: Text {
        Layout.leftMargin: 8
        Layout.topMargin: 16
        Layout.bottomMargin: 10
        color: m3.primaryText
        font { family: m3.font; pixelSize: 14; weight: Font.Medium }
    }

    // Rows joined in a block: big corners outside, small ones between them.
    component Group: ColumnLayout {
        id: grp
        Layout.fillWidth: true
        spacing: m3.gap
        // visible is false while the page is out of sight: then, unchanged
        readonly property var rows: {
            const l = []
            for (let i = 0; i < children.length; i++)
                if (children[i].isRow && children[i].visible) l.push(children[i])
            return l
        }
    }
    component Row_: Rectangle {
        id: row
        readonly property bool isRow: true
        property string title
        property string hint
        property bool pressed: false
        readonly property var mates: parent && parent.rows ? parent.rows : []
        readonly property bool first: mates.length === 0 || mates[0] === row
        readonly property bool last: mates.length === 0 || mates[mates.length - 1] === row
        Layout.fillWidth: true
        topLeftRadius: first || pressed ? m3.outer : m3.inner
        topRightRadius: topLeftRadius
        bottomLeftRadius: last || pressed ? m3.outer : m3.inner
        bottomRightRadius: bottomLeftRadius
        Behavior on topLeftRadius { Spatial {} }
        Behavior on bottomLeftRadius { Spatial {} }
        color: pressed ? m3.rowPressed : m3.row
        border { width: Theme.line(0); color: Theme.ink }
        Behavior on color { Fade {} }
    }
    component Texts: Column {
        property string title
        property string hint
        spacing: 2
        Text {
            width: parent.width
            text: parent.title
            color: m3.text
            elide: Text.ElideRight
            font { family: m3.font; pixelSize: 16; weight: Font.Medium }
        }
        Text {
            width: parent.width
            visible: text !== ""
            text: parent.hint
            color: m3.textDim
            elide: Text.ElideRight
            font { family: m3.font; pixelSize: 13 }
        }
    }

    component NavRow: Row_ {
        id: nav
        property string icon
        signal clicked()
        implicitHeight: 72
        pressed: navTap.pressed
        Rectangle {
            id: badge
            anchors { left: parent.left; leftMargin: 16; verticalCenter: parent.verticalCenter }
            width: 42; height: 42; radius: hp.rad(21)
            color: m3.badge
            border { width: Theme.line(0); color: Theme.ink }
            Icon { anchors.centerIn: parent; text: nav.icon; font.pixelSize: 23; color: m3.text }
        }
        Texts {
            anchors { left: badge.right; leftMargin: 14; right: arrow.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
            title: nav.title; hint: nav.hint
        }
        Icon {
            id: arrow
            anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
            text: "chevron_right"; font.pixelSize: 24; color: m3.textDim
        }
        MouseArea { id: navTap; anchors.fill: parent; onClicked: nav.clicked() }
    }

    // Material's switch: the thumb grows and gets a check when it is on.
    component SwitchRow: Row_ {
        id: sw
        property string option
        readonly property bool on: HyprSettings.values[option] === true
        implicitHeight: hint === "" ? 60 : 72
        pressed: swTap.pressed
        Texts {
            anchors { left: parent.left; leftMargin: 20; right: swTrack.left; rightMargin: 16; verticalCenter: parent.verticalCenter }
            title: sw.title; hint: sw.hint
        }
        Rectangle {
            id: swTrack
            anchors { right: parent.right; rightMargin: 20; verticalCenter: parent.verticalCenter }
            width: 52; height: 32; radius: hp.rad(16)
            color: sw.on ? m3.primary : m3.track
            border.width: Theme.neo ? 3 : sw.on ? 0 : 2
            border.color: m3.outline
            Behavior on color { Fade {} }
            Rectangle {
                property real size: swTap.pressed ? 28 : sw.on ? 24 : 16
                property real centre: sw.on ? 36 : 16
                Behavior on size { Spatial {} }
                Behavior on centre { Spatial {} }
                width: size; height: size; radius: hp.rad(size / 2)
                x: centre - size / 2
                anchors.verticalCenter: parent.verticalCenter
                color: sw.on ? m3.primaryInk : m3.outline
                Behavior on color { Fade {} }
                Icon {
                    anchors.centerIn: parent
                    text: "check"; font.pixelSize: 17; color: m3.primary
                    opacity: sw.on ? 1 : 0
                    scale: sw.on ? 1 : 0.4
                    Behavior on opacity { NumberAnimation { duration: 150 } }
                    Behavior on scale { Spatial {} }
                }
            }
        }
        MouseArea { id: swTap; anchors.fill: parent; onClicked: HyprSettings.set(sw.option, !sw.on) }
    }

    // Joined buttons; the chosen one is a pill with a check.
    component ChoiceRow: Row_ {
        id: ch
        property string option
        property var choices: []
        implicitHeight: chText.implicitHeight + 44 + 12 + 32
        Texts {
            id: chText
            anchors { left: parent.left; leftMargin: 20; right: parent.right; rightMargin: 20; top: parent.top; topMargin: 16 }
            title: ch.title; hint: ch.hint
        }
        Row {
            anchors { left: parent.left; leftMargin: 20; right: parent.right; rightMargin: 20; bottom: parent.bottom; bottomMargin: 16 }
            spacing: m3.gap
            Repeater {
                model: ch.choices
                delegate: Rectangle {
                    id: seg
                    required property var modelData
                    required property int index
                    readonly property bool current: HyprSettings.values[ch.option] === modelData.v
                    width: (parent.width - m3.gap * (ch.choices.length - 1)) / ch.choices.length
                    height: 44
                    topLeftRadius: current || index === 0 ? hp.rad(22) : segTap.pressed ? hp.rad(12) : m3.inner
                    bottomLeftRadius: topLeftRadius
                    topRightRadius: current || index === ch.choices.length - 1 ? hp.rad(22) : segTap.pressed ? hp.rad(12) : m3.inner
                    bottomRightRadius: topRightRadius
                    Behavior on topLeftRadius { Spatial {} }
                    Behavior on topRightRadius { Spatial {} }
                    color: current ? Theme.qsWhite : m3.secondary
                    border { width: Theme.line(0); color: Theme.ink }
                    Behavior on color { Fade {} }
                    Row {
                        anchors.centerIn: parent
                        spacing: 6
                        Icon { visible: seg.current; anchors.verticalCenter: parent.verticalCenter
                               text: "check"; font.pixelSize: 18; color: m3.primaryInk }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: seg.modelData.t
                            color: seg.current ? m3.primaryInk : m3.secondaryInk
                            font { family: m3.font; pixelSize: 15; weight: Font.Medium }
                        }
                    }
                    MouseArea {
                        id: segTap
                        anchors.fill: parent
                        onClicked: ch.option === "hz" ? HyprSettings.setHz(seg.modelData.v)
                                                      : HyprSettings.set(ch.option, seg.modelData.v)
                    }
                }
            }
        }
    }

    // Presets, a colour of one's own (#: opens the keypad below) and no border
    // (transparent, so each window kind has its own choice).
    component SwatchRow: Row_ {
        id: swr
        property string option
        property var presets: []
        readonly property var colors: hp.borderOf(option)
        readonly property string key: colors.join(" ")
        readonly property bool custom: isCustom(key)
        function isCustom(key) {
            return key !== "" && key !== hp.noBorder[0] && !presets.some(p => p.join(" ") === key)
        }
        readonly property bool open: hp.editing === option
        property string draft           // hex digits typed
        property string own             // the last colour of one's own, aarrggbb
        onKeyChanged: if (isCustom(key)) own = key.split(" ")[0]
        readonly property string name: key === "" ? "" : key === hp.noBorder[0] ? "Sin borde"
            : key === (Theme.neo ? "ff000000" : presets[0].join(" ")) ? "Predeterminado" : "#" + colors[0].slice(2).toUpperCase()

        function toggle() {
            if (open) { hp.editing = ""; return }
            draft = own.slice(2).toUpperCase()
            if (own !== "") HyprSettings.setBorder(option, [own])
            hp.editing = option
        }
        function type(k) {
            if (k === "ok") { hp.editing = ""; return }
            if (k === "back") { draft = draft.slice(0, -1); return }
            draft = draft.length >= 6 ? k : draft + k       // a full one: start again
            if (draft.length === 6) HyprSettings.setBorder(option, ["ff" + draft.toLowerCase()])
        }

        readonly property real baseH: 16 + 22 + 12 + 48 + 16
        implicitHeight: baseH + (open ? editor.height + 16 : 0)
        Behavior on implicitHeight { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
        // keep the keypad in sight as it opens
        onHeightChanged: if (open) {
            const end = mapToItem(pageFlick.contentItem, 0, height).y
            if (end > pageFlick.contentY + pageFlick.height) pageFlick.contentY = end - pageFlick.height
        }
        clip: true

        Texts {
            anchors { left: parent.left; leftMargin: 20; right: nameText.left; rightMargin: 8; top: parent.top; topMargin: 16 }
            title: swr.title
        }
        Text {
            id: nameText
            anchors { right: parent.right; rightMargin: 20; top: parent.top; topMargin: 18 }
            text: swr.name
            color: m3.textDim
            font { family: m3.font; pixelSize: 14; weight: Font.Medium }
        }
        Row {
            id: swatches
            x: 20; y: 50
            width: parent.width - 40
            spacing: (width - 48 * (swr.presets.length + 2)) / (swr.presets.length + 1)
            Repeater {
                model: swr.presets
                delegate: BorderSwatch {
                    required property var modelData
                    c0: "#" + modelData[0]
                    c1: "#" + modelData[modelData.length - 1]
                    current: swr.key === modelData.join(" ")
                    onClicked: { hp.editing = ""; HyprSettings.setBorder(swr.option, modelData) }
                }
            }
            BorderSwatch {
                c0: swr.own !== "" ? "#" + swr.own : m3.secondary
                c1: c0
                current: swr.custom
                glyph: "#"
                onClicked: swr.toggle()
            }
            BorderSwatch {
                c0: "transparent"; c1: c0
                current: swr.key === hp.noBorder[0]
                icon: "block"
                onClicked: { hp.editing = ""; HyprSettings.setBorder(swr.option, hp.noBorder) }
            }
        }

        // ── the hex keypad: the on-screen keyboard is under this window ──
        Column {
            id: editor
            x: 20; y: swr.baseH
            width: parent.width - 40
            spacing: 8
            visible: swr.height > swr.baseH + 1
            enabled: swr.open
            Rectangle {
                width: parent.width; height: 48; radius: hp.rad(24)
                color: m3.surface
                border { width: Theme.line(0); color: Theme.ink }
                Text {
                    anchors { left: parent.left; leftMargin: 20; verticalCenter: parent.verticalCenter }
                    textFormat: Text.StyledText
                    text: "#" + swr.draft + '<font color="#5a5a5e">' + "RRGGBB".slice(swr.draft.length) + "</font>"
                    color: m3.text
                    font { family: m3.font; pixelSize: 20; weight: Font.Medium; letterSpacing: 2 }
                }
                Rectangle {
                    anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                    width: 28; height: 28; radius: hp.rad(14)
                    visible: swr.draft.length === 6
                    color: visible ? "#" + swr.draft : "transparent"
                    border { width: 1; color: m3.outline }
                }
            }
            Grid {
                columns: 6
                spacing: 6
                Repeater {
                    model: [..."0123456789ABCDEF", "back", "ok"]
                    delegate: Rectangle {
                        id: cap
                        required property string modelData
                        readonly property bool ok: modelData === "ok"
                        width: (editor.width - 30) / 6; height: 46
                        radius: hp.rad(capTap.pressed ? 10 : 16)
                        border { width: Theme.line(0); color: Theme.ink }
                        color: ok ? Theme.qsWhite : capTap.pressed ? Theme.pick(m3.outline, Theme.mint) : m3.secondary
                        Text {
                            anchors.centerIn: parent
                            visible: cap.modelData.length === 1
                            text: cap.modelData
                            color: m3.text
                            font { family: m3.font; pixelSize: 19; weight: Font.Medium }
                        }
                        Icon {
                            anchors.centerIn: parent
                            visible: cap.modelData.length > 1
                            text: cap.ok ? "check" : "keyboard_backspace"
                            font.pixelSize: 22
                            color: cap.ok ? m3.primaryInk : m3.text
                        }
                        MouseArea { id: capTap; anchors.fill: parent; onClicked: swr.type(cap.modelData) }
                    }
                }
            }
        }
    }
    // Material's slider: thick track cut by a thin handle, a dot at its end.
    // In a page that scrolls: a drag moves it only once it goes sideways; a
    // tap jumps there.
    component SliderRow: Row_ {
        id: sl
        property string option
        property real min: 0
        property real max: 10
        property real step: 1
        property bool percent: false
        property string unit: ""
        readonly property real value: HyprSettings.num(option, min)
        readonly property real frac: Math.max(0, Math.min(1, (value - min) / (max - min)))
        implicitHeight: 92

        Texts {
            anchors { left: parent.left; leftMargin: 20; right: num.left; rightMargin: 8; top: parent.top; topMargin: 14 }
            title: sl.title
        }
        Text {
            id: num
            anchors { right: parent.right; rightMargin: 20; top: parent.top; topMargin: 16 }
            text: sl.percent ? Math.round(sl.value * 100) + " %"
                : (sl.step < 1 ? sl.value.toFixed(1) : String(Math.round(sl.value))) + (sl.unit ? " " + sl.unit : "")
            color: drag.sliding ? m3.primaryText : m3.textDim
            font { family: m3.font; pixelSize: 14; weight: Font.Medium }
        }
        Item {
            id: track
            anchors { left: parent.left; right: parent.right; leftMargin: 20; rightMargin: 20
                      bottom: parent.bottom; bottomMargin: 10 }
            height: 40
            readonly property real hx: sl.frac * (width - 4)       // left of the handle's place
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: Math.max(0, track.hx - 6); height: 20
                visible: width > 2
                topLeftRadius: hp.rad(8); bottomLeftRadius: topLeftRadius; topRightRadius: hp.rad(2); bottomRightRadius: topRightRadius
                color: m3.slide
                border { width: Theme.line(0); color: Theme.ink }
            }
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                x: track.hx + 10
                width: Math.max(0, track.width - x); height: 20
                visible: width > 2
                topLeftRadius: hp.rad(2); bottomLeftRadius: topLeftRadius; topRightRadius: hp.rad(8); bottomRightRadius: topRightRadius
                color: m3.secondary
                border { width: Theme.line(0); color: Theme.ink }
                Rectangle {
                    visible: parent.width > 18
                    anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                    width: 4; height: 4; radius: hp.rad(2)
                    color: Theme.edge(m3.primary)
                }
            }
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                x: track.hx + 2 - width / 2
                width: Theme.neo ? 6 : drag.sliding ? 2 : 4; height: 36; radius: hp.rad(width / 2)
                Behavior on width { Spatial {} }
                color: Theme.edge(m3.primary)
            }
        }
        MouseArea {
            id: drag
            anchors.fill: parent
            property real x0: 0
            property real y0: 0
            property bool sliding: false
            property bool tap: false        // has not left its place
            preventStealing: sliding
            function put(mx) {
                const f = Math.max(0, Math.min(1, (mx - track.x - 2) / (track.width - 4)))
                const n = Math.round((sl.min + f * (sl.max - sl.min)) / sl.step) * sl.step
                HyprSettings.set(sl.option, Math.round(n * 100) / 100)
            }
            onPressed: mouse => { x0 = mouse.x; y0 = mouse.y; sliding = false; tap = true }
            onPositionChanged: mouse => {
                const dx = Math.abs(mouse.x - x0), dy = Math.abs(mouse.y - y0)
                if (tap && Math.max(dx, dy) > 8) { tap = false; sliding = dx > dy }
                if (sliding) put(mouse.x)
            }
            onReleased: mouse => { if (tap) put(mouse.x); tap = sliding = false }
            onCanceled: tap = sliding = false
        }
    }

    component PillButton: Rectangle {
        id: pb
        property string icon
        property string label
        property bool filled: false
        property bool white: false
        signal clicked()
        readonly property color ink: filled || white ? m3.primaryInk : m3.secondaryInk
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.preferredWidth: 1
        radius: hp.rad(pbTap.pressed ? 14 : height / 2)        // Material: squarer while pressed
        Behavior on radius { Spatial {} }
        color: white ? (pbTap.pressed ? Theme.qsWhitePress : Theme.qsWhite) : filled ? m3.primary : m3.secondary
        Behavior on color { Fade {} }
        opacity: enabled ? 1 : 0.38
        border { width: Theme.line(0); color: Theme.ink }
        Row {
            anchors.centerIn: parent
            spacing: 8
            Icon { anchors.verticalCenter: parent.verticalCenter; text: pb.icon; font.pixelSize: pb.label === "" ? 28 : 21; color: pb.ink }
            Text {
                visible: text !== ""
                anchors.verticalCenter: parent.verticalCenter
                text: pb.label
                color: pb.ink
                font { family: m3.font; pixelSize: 16; weight: Font.Medium }
            }
        }
        MouseArea { id: pbTap; anchors.fill: parent; onClicked: pb.clicked() }
    }

    // ── preview: two windows, real size ─────────────────────────────────
    component Preview: Rectangle {
        id: preview
        Layout.fillWidth: true
        implicitHeight: hp.height > 800 ? 150 : 96
        radius: m3.outer
        clip: true
        color: Theme.pick("#48484a", Theme.panelBack)
        readonly property real out: HyprSettings.num("general.gaps_out", 6)
        readonly property real gap: 2 * HyprSettings.num("general.gaps_in", Theme.pick(7, 10))
        readonly property real winW: (width - 2 * out - gap) / 2
        PreviewWindow {
            x: preview.out; y: preview.out
            width: preview.winW; height: preview.height - 2 * preview.out
            focused: true
        }
        PreviewWindow {
            x: preview.out + preview.winW + preview.gap; y: preview.out
            width: preview.winW; height: preview.height - 2 * preview.out
        }
    }
    component PreviewWindow: Rectangle {
        id: win
        property bool focused: false
        readonly property real line: HyprSettings.num("general.border_size", 2)
        readonly property var cols: hp.borderOf(focused ? "general.col.active_border" : "general.col.inactive_border")
        readonly property color c0: cols.length ? "#" + cols[0] : "#aa595959"
        readonly property color c1: cols.length ? "#" + cols[cols.length - 1] : "#aa595959"
        radius: Math.min(HyprSettings.num("decoration.rounding", 30), height / 2)
        opacity: HyprSettings.num(focused ? "decoration.active_opacity" : "decoration.inactive_opacity", 1)
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: win.c0 }
            GradientStop { position: 1; color: win.c1 }
        }
        Rectangle {
            anchors { fill: parent; margins: win.line }
            radius: Math.max(0, win.radius - win.line)
            color: Theme.pick("#121214", "#ffffff")
            Text {
                anchors.centerIn: parent
                text: win.focused ? "Activa" : "Inactiva"
                color: win.focused ? m3.text : m3.textDim
                font { family: m3.font; pixelSize: 13; weight: Font.Medium }
            }
        }
    }
}
