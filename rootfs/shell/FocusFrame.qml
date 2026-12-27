// The "tarjeta" theme: tells which card is under the finger, so the focus
// ring (FocusRing.qml) can travel to it. The PointHandler only watches: the
// touch still reaches what is below.
import QtQuick

Item {
    signal touched()
    anchors.fill: parent
    z: 10
    PointHandler { onActiveChanged: if (active) parent.touched() }
}
