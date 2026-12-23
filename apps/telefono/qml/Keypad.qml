// The keypad. What is typed also looks for contacts, by number or by the
// letters of the keys (262 = Ana).
import QtQuick
import Telefono

Item {
    id: page
    property string typed: ""
    readonly property var found: {
        const q = typed.replace(/[^0-9]/g, "")
        if (q.length < 2) return []
        const out = []
        for (const p of win.people) {
            const byName = Fmt.t9(p.name).split(/[^0-9]+/).some(w => w.startsWith(q)) || Fmt.t9(p.name).replace(/ /g, "").startsWith(q)
            for (const n of p.phones)
                if (byName || n.number.replace(/[^0-9]/g, "").includes(q)) { out.push({ name: p.name, photo: p.photo, number: n.number }); break }
            if (out.length === 3) break
        }
        return out
    }

    Item {
        id: left
        width: win.wide ? parent.width * 0.42 : parent.width
        anchors { top: parent.top; bottom: win.wide ? parent.bottom : keys.top }
        Column {
            width: parent.width - 20; x: 10
            anchors.bottom: numberBox.top; anchors.bottomMargin: 10
            Repeater {
                model: page.found
                Rectangle {
                    id: hit
                    required property var modelData
                    width: parent.width; height: 62; radius: Theme.radius
                    color: hTap.pressed ? Theme.cardPress : "transparent"
                    Avatar { id: hav; x: 12; anchors.verticalCenter: parent.verticalCenter; size: 42; name: hit.modelData.name; photo: hit.modelData.photo || "" }
                    Column {
                        anchors { left: hav.right; leftMargin: 14; verticalCenter: parent.verticalCenter }
                        T { text: hit.modelData.name; font.pixelSize: 16 }
                        T { text: hit.modelData.number; font.pixelSize: 13; color: Theme.fgDim }
                    }
                    MouseArea { id: hTap; anchors.fill: parent; onClicked: page.typed = hit.modelData.number }
                }
            }
        }
        Item {
            id: numberBox
            anchors.bottom: parent.bottom
            width: parent.width; height: 84
            T {
                anchors { left: parent.left; right: parent.right; leftMargin: 64; rightMargin: 64; verticalCenter: parent.verticalCenter }
                horizontalAlignment: Text.AlignHCenter
                text: page.typed === "" ? "" : Fmt.number(page.typed)
                font.pixelSize: 40; fontSizeMode: Text.HorizontalFit; minimumPixelSize: 18
                elide: Text.ElideLeft
            }
            Sym {
                anchors { right: parent.right; rightMargin: 24; verticalCenter: parent.verticalCenter }
                visible: page.typed !== ""
                text: "backspace"; color: Theme.fgDim; font.pixelSize: 26
                MouseArea {
                    anchors.fill: parent; anchors.margins: -16
                    onClicked: page.typed = page.typed.replace(/\s+$/, "").slice(0, -1)
                    onPressAndHold: page.typed = ""
                }
            }
        }
    }

    Column {
        id: keys
        readonly property int gap: win.wide ? 8 : 14
        readonly property int size: win.wide ? Math.min(70, (page.height - 5 * gap) / 5) : 92
        anchors { right: parent.right; bottom: parent.bottom; bottomMargin: win.wide ? 6 : 26 }
        width: win.wide ? parent.width * 0.58 : parent.width
        spacing: gap
        Grid {
            anchors.horizontalCenter: parent.horizontalCenter
            columns: 3; rowSpacing: keys.gap; columnSpacing: win.wide ? 40 : 34
            Repeater {
                model: [["1", ""], ["2", "ABC"], ["3", "DEF"], ["4", "GHI"], ["5", "JKL"], ["6", "MNO"], ["7", "PQRS"], ["8", "TUV"], ["9", "WXYZ"], ["*", ""], ["0", "+"], ["#", ""]]
                Rectangle {
                    id: key
                    required property var modelData
                    width: keys.size; height: keys.size; radius: keys.size / 2
                    color: kTap.pressed ? Theme.accent : Theme.card
                    Behavior on color { ColorAnimation { duration: kTap.pressed ? 0 : 220 } }
                    Column {
                        anchors.centerIn: parent
                        T { anchors.horizontalCenter: parent.horizontalCenter; text: key.modelData[0]; font.pixelSize: keys.size * 0.38; color: kTap.pressed ? "#000000" : Theme.fg }
                        T { visible: key.modelData[1] !== ""; anchors.horizontalCenter: parent.horizontalCenter; text: key.modelData[1]; font.pixelSize: 11; font.letterSpacing: 1.5; color: kTap.pressed ? "#000000" : Theme.fgDim }
                    }
                    MouseArea {
                        id: kTap; anchors.fill: parent
                        // on press, so that fast typing loses nothing
                        onPressed: page.typed += key.modelData[0]
                        onPressAndHold: if (key.modelData[0] === "0") page.typed = page.typed.slice(0, -1) + "+"
                    }
                }
            }
        }
        Item {
            anchors.horizontalCenter: parent.horizontalCenter
            width: 3 * keys.size + 68; height: keys.size
            Rectangle {
                anchors.centerIn: parent
                width: keys.size; height: keys.size; radius: keys.size / 2
                color: Theme.accent
                opacity: page.typed === "" ? 0.35 : 1
                scale: goTap.pressed ? 0.93 : 1
                Behavior on scale { NumberAnimation { duration: 110 } }
                Sym { anchors.centerIn: parent; text: "call"; filled: true; color: Theme.accentInk; font.pixelSize: keys.size * 0.42 }
                MouseArea {
                    id: goTap; anchors.fill: parent
                    onClicked: {
                        if (page.typed !== "") { win.dial(page.typed); return }
                        // empty: the last number called, to look at before calling
                        const c = win.calls.find(x => !x.incoming)
                        if (c) page.typed = c.number
                    }
                }
            }
            Sym {
                anchors { right: parent.right; rightMargin: keys.size / 2 - 13; verticalCenter: parent.verticalCenter }
                visible: page.typed !== ""
                text: "chat_bubble"; color: Theme.fgDim; font.pixelSize: 26
                MouseArea { anchors.fill: parent; anchors.margins: -18; onClicked: Tel.launch("messages", page.typed) }
            }
        }
    }
}
