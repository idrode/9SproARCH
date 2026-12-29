// Something comes in as its panel opens: its `k` goes from 0 to 1 with a
// small bounce, a bit later for each one after the first (order).
import QtQuick

SequentialAnimation {
    id: rise
    property var item
    property int order: 0
    property int wait: 90            // while the panel itself starts to grow
    PropertyAction { target: rise.item; property: "k"; value: 0 }
    PauseAnimation { duration: rise.wait + Math.min(rise.order, 9) * 32 }
    NumberAnimation { target: rise.item; property: "k"; to: 1; duration: 380; easing.type: Easing.OutBack; easing.overshoot: 1.5 }
}
