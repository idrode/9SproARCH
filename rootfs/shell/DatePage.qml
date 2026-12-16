// The island's date page. Top: on the left the selected day's number, big,
// with the weekday (mint) and the month; on the right the month, Monday
// first, ‹ › to change it, today in a mint circle, the selected day in a
// mint ring, a dot under days with events. Tap a day to select it.
// Below: the selected day's events (time, title, a bell when it has an
// alarm, × to delete) and "Añadir evento", which opens the form: title,
// hour and minute (− / +, held down they repeat), alarm (none, on time,
// 5 / 15 / 30 min or 1 h before), Cancelar / Guardar. Events.qml keeps
// them and rings the alarms.
import QtQuick
import QtQuick.Layouts

ColumnLayout {
    id: page
    property real viewWidth: 500
    width: viewWidth
    spacing: 12

    readonly property date now: Status.now
    readonly property var loc: Qt.locale("es_ES")
    function cap(s) { return s.charAt(0).toUpperCase() + s.slice(1) }

    // the selected day (defaults to today) and the month shown
    property date sel: new Date(now.getFullYear(), now.getMonth(), now.getDate())
    property int shownYear: now.getFullYear()
    property int shownMon: now.getMonth()
    function shiftMonth(d) {
        const t = new Date(shownYear, shownMon + d, 1)
        shownYear = t.getFullYear(); shownMon = t.getMonth()
    }
    readonly property var selEvents: Events.dayEvents(sel.getFullYear(), sel.getMonth(), sel.getDate())

    // ── The form ────────────────────────────────────────────────────────
    property bool adding: false
    property int fHour: 9
    property int fMin: 0
    property int fAlarm: 0           // minutes before, -1 = none
    property bool typedHere: false   // we showed the keyboard
    function startAdd() {
        const n = new Date()
        fHour = (n.getHours() + 1) % 24; fMin = 0; fAlarm = 0
        titleIn.text = ""
        adding = true
        Events.editing = true
    }
    function endAdd() {
        adding = false
        Events.editing = false
        titleIn.focus = false
        if (typedHere && Status.keyboardShown) Status.setKeyboard(false)
        typedHere = false
    }
    function save() {
        const at = new Date(sel.getFullYear(), sel.getMonth(), sel.getDate(), fHour, fMin).getTime()
        Events.add(titleIn.text.trim() || "Evento", at, fAlarm)
        endAdd()
    }
    // the island closed under the form: drop it
    Connections {
        target: Events
        function onEditingChanged() { if (!Events.editing && page.adding) page.endAdd() }
    }
    function two(n) { return n < 10 ? "0" + n : "" + n }

    // ── Day and month ───────────────────────────────────────────────────
    RowLayout {
        Layout.fillWidth: true
        spacing: 24

        Column {
            Layout.alignment: Qt.AlignVCenter
            Layout.preferredWidth: 150
            spacing: 0
            Text {
                text: page.sel.getDate()
                color: Theme.fg
                font { family: Theme.barFont; pixelSize: 72; weight: Font.Light }
            }
            Text {
                text: page.cap(page.sel.toLocaleDateString(page.loc, "dddd"))
                color: Theme.qsMintText
                font { family: Theme.barFont; pixelSize: 18; bold: true }
            }
            Text {
                text: page.sel.toLocaleDateString(page.loc, "MMMM yyyy")
                color: Theme.qsMuted
                font { family: Theme.barFont; pixelSize: 15 }
            }
        }

        Column {
            id: month
            Layout.alignment: Qt.AlignVCenter
            Layout.fillWidth: true
            spacing: 2
            readonly property real cellW: Math.floor(width / 7)
            readonly property int year: page.shownYear
            readonly property int mon: page.shownMon
            readonly property int offset: (new Date(year, mon, 1).getDay() + 6) % 7   // Monday first
            readonly property int days: new Date(year, mon + 1, 0).getDate()

            // ‹ month ›
            Item {
                width: parent.width; height: 30
                Icon {
                    anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                    width: 40; height: 30
                    text: "chevron_left"; font.pixelSize: 24; color: Theme.qsSoft
                    TapHandler { onTapped: page.shiftMonth(-1) }
                }
                Text {
                    anchors.centerIn: parent
                    text: page.cap(new Date(month.year, month.mon, 1).toLocaleDateString(page.loc, "MMMM yyyy"))
                    color: Theme.fg
                    font { family: Theme.barFont; pixelSize: 14; bold: true }
                }
                Icon {
                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                    width: 40; height: 30
                    text: "chevron_right"; font.pixelSize: 24; color: Theme.qsSoft
                    TapHandler { onTapped: page.shiftMonth(1) }
                }
            }
            Row {
                Repeater {
                    model: ["L", "M", "X", "J", "V", "S", "D"]
                    Text {
                        required property string modelData
                        width: month.cellW
                        horizontalAlignment: Text.AlignHCenter
                        text: modelData
                        color: Theme.qsFaint
                        font { family: Theme.barFont; pixelSize: 12; bold: true }
                    }
                }
            }
            Grid {
                columns: 7
                Repeater {
                    model: Math.ceil((month.offset + month.days) / 7) * 7
                    Item {
                        required property int index
                        readonly property int day: index - month.offset + 1
                        readonly property bool inMonth: day >= 1 && day <= month.days
                        readonly property bool today: inMonth && month.year === page.now.getFullYear()
                                                      && month.mon === page.now.getMonth() && day === page.now.getDate()
                        readonly property bool picked: inMonth && month.year === page.sel.getFullYear()
                                                       && month.mon === page.sel.getMonth() && day === page.sel.getDate()
                        readonly property bool busy: inMonth && Events.events.length >= 0
                                                     && Events.hasEvents(month.year, month.mon, day)
                        width: month.cellW; height: 30
                        Rectangle {
                            anchors.centerIn: parent
                            width: 28; height: 28; radius: Theme.r(14)
                            color: parent.today ? Theme.qsMint : "transparent"
                            border.width: parent.picked && !parent.today || Theme.neo ? 2 : 0
                            border.color: Theme.edge(Theme.qsMint)
                            visible: parent.today || parent.picked
                        }
                        Text {
                            anchors.centerIn: parent
                            visible: parent.inMonth
                            text: parent.day
                            color: parent.today ? Theme.qsMintInk : Theme.fg
                            font { family: Theme.barFont; pixelSize: 14; bold: parent.today || parent.picked }
                        }
                        Rectangle {     // has events
                            visible: parent.busy
                            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 0 }
                            width: 4; height: 4; radius: Theme.r(2)
                            color: parent.today ? Theme.fg : Theme.qsMintText
                        }
                        TapHandler {
                            enabled: parent.inMonth && !page.adding
                            onTapped: page.sel = new Date(month.year, month.mon, parent.day)
                        }
                    }
                }
            }
        }
    }

    // ── The day's events ────────────────────────────────────────────────
    ColumnLayout {
        Layout.fillWidth: true
        visible: !page.adding
        spacing: 6

        Repeater {
            model: page.selEvents
            Rectangle {
                required property var modelData
                Layout.fillWidth: true
                implicitHeight: 44
                radius: Theme.r(14)
                color: Theme.pick("#141716", "#ffffff")
                border { width: Theme.line(0); color: Theme.ink }
                RowLayout {
                    anchors { fill: parent; leftMargin: 14; rightMargin: 4 }
                    spacing: 12
                    Text {
                        text: Qt.formatDateTime(new Date(modelData.at), "HH:mm")
                        color: Theme.qsMintText
                        font { family: Theme.barFont; pixelSize: 16; bold: true }
                    }
                    Text {
                        Layout.fillWidth: true
                        text: modelData.title
                        elide: Text.ElideRight
                        color: Theme.fg
                        font { family: Theme.barFont; pixelSize: 16 }
                    }
                    Icon {
                        visible: modelData.alarm >= 0
                        text: modelData.fired && modelData.snooze === 0 ? "notifications_off" : "notifications_active"
                        font.pixelSize: 18
                        color: modelData.fired && modelData.snooze === 0 ? Theme.qsFaint : Theme.qsMintText
                    }
                    Text {
                        visible: modelData.alarm > 0
                        text: modelData.alarm >= 60 ? (modelData.alarm / 60) + " h" : modelData.alarm + "′"
                        color: Theme.qsMuted
                        font { family: Theme.barFont; pixelSize: 13 }
                    }
                    Icon {
                        Layout.preferredWidth: 40; Layout.preferredHeight: 40
                        text: "close"; font.pixelSize: 20; color: Theme.qsMuted
                        TapHandler { onTapped: Events.remove(modelData.id) }
                    }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Text {
                Layout.fillWidth: true
                visible: page.selEvents.length === 0
                text: "Sin eventos"
                color: Theme.qsFaint
                font { family: Theme.barFont; pixelSize: 15 }
            }
            Item { Layout.fillWidth: true; visible: page.selEvents.length > 0 }
            Rectangle {
                implicitWidth: addRow.implicitWidth + 32; implicitHeight: 40; radius: Theme.r(20)
                color: Theme.qsMint
                border { width: Theme.line(0); color: Theme.ink }
                HardShadow { off: 4 }
                scale: addTap.pressed ? 0.95 : 1
                Behavior on scale { NumberAnimation { duration: Theme.animFast } }
                Row {
                    id: addRow
                    anchors.centerIn: parent
                    spacing: 6
                    Icon { text: "add"; font.pixelSize: 20; color: Theme.qsMintInk }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Añadir evento"
                        color: Theme.qsMintInk
                        font { family: Theme.barFont; pixelSize: 15; bold: true }
                    }
                }
                TapHandler { id: addTap; onTapped: page.startAdd() }
            }
        }
    }

    // ── The form ────────────────────────────────────────────────────────
    ColumnLayout {
        Layout.fillWidth: true
        visible: page.adding
        spacing: 12

        // title
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 46
            radius: Theme.r(23)
            color: Theme.qsField
            border.width: Theme.line(1)
            border.color: Theme.edge(titleIn.activeFocus ? Theme.qsMint : "#333333")
            TextInput {
                id: titleIn
                anchors { fill: parent; leftMargin: 18; rightMargin: 18 }
                verticalAlignment: TextInput.AlignVCenter
                color: Theme.fg
                font { family: Theme.barFont; pixelSize: 16 }
                clip: true
                selectByMouse: false
                onAccepted: page.save()
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: titleIn.text === ""
                    text: "Título del evento"
                    color: Theme.qsFaint
                    font: titleIn.font
                }
            }
            TapHandler {
                onTapped: {
                    titleIn.forceActiveFocus()
                    if (!Status.keyboardShown) { Status.setKeyboard(true); page.typedHere = true }
                }
            }
        }

        // time: − HH + : − MM +
        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            spacing: 6
            Repeater {
                model: ["h", "m"]
                RowLayout {
                    required property string modelData
                    required property int index
                    spacing: 6
                    Text {     // the colon between hour and minute
                        visible: index === 1
                        text: ":"
                        color: Theme.fg
                        font { family: Theme.barFont; pixelSize: 40; weight: Font.Light }
                    }
                    Repeater {
                        model: [-1, 0, 1]
                        Item {
                            id: stepper
                            required property int modelData
                            readonly property string unit: parent.modelData
                            implicitWidth: modelData === 0 ? 74 : 46
                            implicitHeight: 52
                            function step() {
                                if (unit === "h") page.fHour = (page.fHour + modelData + 24) % 24
                                else page.fMin = (page.fMin + modelData * 5 + 60) % 60
                            }
                            Text {
                                visible: parent.modelData === 0
                                anchors.centerIn: parent
                                text: page.two(parent.unit === "h" ? page.fHour : page.fMin)
                                color: Theme.fg
                                font { family: Theme.barFont; pixelSize: 40; weight: Font.Light }
                            }
                            Rectangle {
                                visible: parent.modelData !== 0
                                anchors.centerIn: parent
                                width: 46; height: 46; radius: Theme.r(23)
                                color: stepTap.pressed ? Theme.pick("#2e3331", Theme.mint) : Theme.qsField
                                border { width: Theme.line(0); color: Theme.ink }
                                Icon {
                                    anchors.centerIn: parent
                                    text: stepper.modelData < 0 ? "remove" : "add"
                                    font.pixelSize: 22; color: Theme.fg
                                }
                                TapHandler {
                                    id: stepTap
                                    onTapped: stepper.step()
                                    onLongPressed: repeat.start()
                                    onPressedChanged: if (!pressed) repeat.stop()
                                }
                                Timer { id: repeat; interval: 110; repeat: true; onTriggered: stepper.step() }
                            }
                        }
                    }
                }
            }
        }

        // alarm
        Flow {
            Layout.fillWidth: true
            spacing: 8
            Icon { height: 34; text: "alarm"; font.pixelSize: 20; color: Theme.qsSoft }
            Repeater {
                model: [{ t: "No", v: -1 }, { t: "A la hora", v: 0 }, { t: "5 min", v: 5 },
                        { t: "15 min", v: 15 }, { t: "30 min", v: 30 }, { t: "1 h", v: 60 }]
                Rectangle {
                    required property var modelData
                    readonly property bool on: page.fAlarm === modelData.v
                    width: chip.implicitWidth + 26; height: 34; radius: Theme.r(17)
                    color: on ? Theme.qsMint : Theme.qsField
                    border { width: Theme.neo ? 2 : 0; color: Theme.ink }
                    Behavior on color { ColorAnimation { duration: Theme.animFast } }
                    Text {
                        id: chip
                        anchors.centerIn: parent
                        text: parent.modelData.t
                        color: parent.on ? Theme.qsMintInk : Theme.fg
                        font { family: Theme.barFont; pixelSize: 14; bold: parent.on }
                    }
                    TapHandler { onTapped: page.fAlarm = parent.modelData.v }
                }
            }
        }

        // Cancelar / Guardar
        RowLayout {
            Layout.fillWidth: true
            spacing: 10
            Repeater {
                model: [{ t: "Cancelar", k: "cancel" }, { t: "Guardar", k: "save" }]
                Rectangle {
                    required property var modelData
                    Layout.fillWidth: true
                    implicitHeight: 46; radius: Theme.r(23)
                    color: modelData.k === "save" ? Theme.qsMint : Theme.qsField
                    border { width: Theme.line(0); color: Theme.ink }
                    scale: btnTap.pressed ? 0.96 : 1
                    Behavior on scale { NumberAnimation { duration: Theme.animFast } }
                    Text {
                        anchors.centerIn: parent
                        text: parent.modelData.t
                        color: parent.modelData.k === "save" ? Theme.qsMintInk : Theme.fg
                        font { family: Theme.barFont; pixelSize: 16; bold: true }
                    }
                    TapHandler {
                        id: btnTap
                        onTapped: parent.modelData.k === "save" ? page.save() : page.endAdd()
                    }
                }
            }
        }
    }
}
