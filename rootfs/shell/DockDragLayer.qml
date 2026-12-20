// The icon being dragged to, from or along the dock (DockApps.qml), under
// the finger and over everything. Takes no input: the touch belongs to the
// window where it was pressed. Mapped only during a drag.
import Quickshell
import Quickshell.Wayland
import QtQuick

PanelWindow {
    id: layer
    visible: DockApps.active && DockApps.moved
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "nx769j-dock-drag"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    mask: Region {}

    readonly property bool leaving: DockApps.settling && !DockApps.over && !DockApps.landing
    readonly property var entry: DockApps.appId !== "" ? DesktopEntries.byId(DockApps.appId) : null

    Item {
        id: ghost
        width: Theme.dockIcon; height: Theme.dockIcon
        x: DockApps.x - width / 2
        y: DockApps.y - height / 2
        Behavior on x { enabled: DockApps.settling; NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }
        Behavior on y { enabled: DockApps.settling; NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }

        AppIcon {
            anchors.fill: parent
            icon: layer.entry ? layer.entry.icon : ""
            // let go: to its size where it lands (a folder's small icon is smaller)
            scale: layer.leaving ? 0.4 : DockApps.settling ? DockApps.landSize / Theme.dockIcon : 1.15
            opacity: layer.leaving ? 0 : 1
            Behavior on scale   { NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }
            Behavior on opacity { NumberAnimation { duration: 200 } }
        }
    }
}
