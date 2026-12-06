// Vertical drag that moves the quick settings (QuickPanel.qml) with the
// finger: on the bar's pull zone, on the card and on the dimmed screen.
import QtQuick

DragHandler {
    required property var panel
    target: null
    xAxis.enabled: false
    dragThreshold: 4
    onActiveChanged: active ? panel.dragStart() : panel.dragEnd()
    onCanceled: if (panel.dragging) panel.dragEnd()
    onActiveTranslationChanged: if (active) panel.dragMove(activeTranslation.y)
}
