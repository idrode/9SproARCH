// A slider with its name and value: moved(v) while the finger drags.
import QtQuick
import QtQuick.Controls.Basic
import Fondos

Item {
    id: root
    property string label
    property real from: 0
    property real to: 1
    property real value: 0
    property real normal: NaN                  // a tap on the name goes back to it
    property var show: v => Math.round(v)      // how the value reads
    property var paint: null                   // the track's colours, for the hue
    signal moved(real v)
    width: parent ? parent.width : 400; height: 42
    T {
        x: 20; width: 86; height: parent.height
        text: root.label; font.pixelSize: 13; color: Theme.fgDim; elide: Text.ElideRight
        MouseArea { anchors.fill: parent; enabled: !isNaN(root.normal); onClicked: root.moved(root.normal) }
    }
    Slider {
        id: s
        x: 106; width: parent.width - 106 - 74; height: parent.height
        from: root.from; to: root.to
        onMoved: root.moved(value)
        // the value from outside, except while the finger has it
        Binding on value { value: root.value; when: !s.pressed; restoreMode: Binding.RestoreNone }
        background: Rectangle {
            id: track
            x: s.leftPadding; y: s.height / 2 - 3; width: s.availableWidth; height: 6; radius: 3; color: Theme.cardPress
            Rectangle { visible: !root.paint; width: s.visualPosition * parent.width; height: 6; radius: 3; color: Theme.accent }
            Rectangle {
                visible: !!root.paint; anchors.fill: parent; radius: 3
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0; color: root.paint ? root.paint(0) : "black" }
                    GradientStop { position: 0.17; color: root.paint ? root.paint(0.17) : "black" }
                    GradientStop { position: 0.33; color: root.paint ? root.paint(0.33) : "black" }
                    GradientStop { position: 0.5; color: root.paint ? root.paint(0.5) : "black" }
                    GradientStop { position: 0.67; color: root.paint ? root.paint(0.67) : "black" }
                    GradientStop { position: 0.83; color: root.paint ? root.paint(0.83) : "black" }
                    GradientStop { position: 1; color: root.paint ? root.paint(1) : "black" }
                }
            }
        }
        handle: Rectangle {
            x: s.leftPadding + s.visualPosition * (s.availableWidth - width); y: (s.height - height) / 2
            width: 26; height: 26; radius: 13; color: s.pressed ? Theme.fg : Theme.accent
        }
    }
    T { x: parent.width - 66; width: 52; height: parent.height; horizontalAlignment: Text.AlignRight; text: root.show(root.value); font.pixelSize: 13 }
}
