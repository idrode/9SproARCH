// One finger draws or taps; two move and zoom. A second finger cancels the
// stroke that the first had begun.
import QtQuick

MultiPointTouchArea {
    id: root
    signal began(real x, real y)
    signal moved(real x, real y, real dx, real dy)
    signal ended(bool wasTap, real x, real y)
    signal cancelled()
    signal pinched(real factor, real x, real y, real dx, real dy)

    property bool two: false        // stays until all fingers are up
    property bool one: false
    property real far: 0
    property point start
    property point last
    property real gap: 0
    property point mid

    minimumTouchPoints: 1; maximumTouchPoints: 2
    mouseEnabled: true
    touchPoints: [ TouchPoint { id: a }, TouchPoint { id: b } ]
    function measure() {
        gap = Math.max(1, Math.hypot(a.x - b.x, a.y - b.y))
        mid = Qt.point((a.x + b.x) / 2, (a.y + b.y) / 2)
    }
    onPressed: {
        if (a.pressed && b.pressed) {
            if (one) { one = false; cancelled() }
            two = true; measure()
        } else if (!two) {
            const p = a.pressed ? a : b
            one = true; far = 0; start = last = Qt.point(p.x, p.y)
            began(p.x, p.y)
        }
    }
    onUpdated: {
        if (two && a.pressed && b.pressed) {
            const g = gap, m = mid
            measure()
            pinched(gap / g, mid.x, mid.y, mid.x - m.x, mid.y - m.y)
        } else if (one) {
            const p = a.pressed ? a : b
            far = Math.max(far, Math.hypot(p.x - start.x, p.y - start.y))
            moved(p.x, p.y, p.x - last.x, p.y - last.y)
            last = Qt.point(p.x, p.y)
        }
    }
    onReleased: {
        if (one) { one = false; ended(far < 10, last.x, last.y) }
        if (!a.pressed && !b.pressed) two = false
    }
    onCanceled: { if (one) { one = false; cancelled() } two = false }
}
