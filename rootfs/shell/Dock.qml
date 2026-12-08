import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import QtQuick

// Android-like dock: a row of app icons at the bottom of the screen.
// A tap opens the app on the workspace shown.
//
//   floating: false .. lives on the layer *below* the windows, so it shows
//                      on an empty workspace (the "home" gesture goes to
//                      one) and windows cover it.
//   floating: true ... over the apps (Android 12L transient taskbar): a
//                      short swipe up from the bottom bar shows it
//                      (Gestures.qml); an app launch, a tap outside or a
//                      few seconds untouched hide it. Closed, it takes no
//                      input at all.
PanelWindow {
    id: root

    property bool floating: false
    // The home dock only on an empty workspace: behind tiled windows it
    // would peek through the gaps between them.
    readonly property bool workspaceEmpty: {
        const ws = Hyprland.focusedWorkspace
        return !ws || !ws.toplevels || ws.toplevels.values.length === 0
    }
    property bool shown: !floating && workspaceEmpty
    function show() { shown = true; hideTimer.restart() }
    function hide() { if (floating) shown = false }
    Timer { id: hideTimer; interval: 4000; onTriggered: root.hide() }

    // Desktop entry ids (/usr/share/applications/<id>.desktop), left to right.
    property var apps: [
        "org.gnome.Calls",       // llamadas
        "sm.puri.Chatty",        // SMS
        "org.telegram.desktop",
        "droidloom-f4f9bb365ee1c8a24aa94a12a2b0354c",   // Firefox para Android (Droidloom)
        "kitty",
        "nx769j-github",         // GitHub CLI en kitty
    ]

    WlrLayershell.namespace: floating ? "nx769j-dock-floating" : "nx769j-dock"
    WlrLayershell.layer: floating ? WlrLayer.Overlay : WlrLayer.Bottom
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    exclusiveZone: 0
    exclusionMode: ExclusionMode.Ignore
    // Floating: the whole screen (above the bottom bar), so a tap outside
    // the dock can hide it; no input at all while hidden.
    anchors { bottom: true; left: true; right: true; top: floating }
    margins.bottom: floating ? Theme.navHeight : 0
    implicitHeight: Theme.dockHeight + Theme.dockMargin
    color: "transparent"
    mask: Region { item: !root.shown ? nothing : root.floating ? outside : plate }
    Item { id: nothing; width: 0; height: 0 }

    Item {
        id: outside
        anchors.fill: parent
        TapHandler {
            enabled: root.floating && root.shown
            onTapped: eventPoint => {
                if (!plate.contains(outside.mapToItem(plate, eventPoint.position))) root.hide()
            }
        }
    }

    Rectangle {
        id: plate
        anchors.horizontalCenter: parent.horizontalCenter
        y: !root.floating ? 0
           : root.shown ? root.height - Theme.dockHeight - Theme.dockMargin
           : root.height + 8
        opacity: root.shown ? 1 : 0
        Behavior on y { enabled: root.floating; NumberAnimation { duration: Theme.animNormal; easing.type: Easing.OutCubic } }
        Behavior on opacity { NumberAnimation { duration: Theme.animFast } }
        height: Theme.dockHeight
        width: row.implicitWidth + 2 * Theme.dockPad
        radius: height / 2
        color: Theme.dockBg
        border.color: Theme.islandEdge
        border.width: 1

        Row {
            id: row
            anchors.centerIn: parent
            spacing: Theme.dockSpacing

            Repeater {
                model: root.apps

                Item {
                    id: slot
                    required property string modelData
                    // Desktop entries load after the shell starts: touching the
                    // list re-runs the lookup when it fills in (byId alone does not).
                    readonly property var entry: {
                        DesktopEntries.applications.values.length;
                        return DesktopEntries.byId(modelData);
                    }
                    visible: entry !== null
                    width: Theme.dockIcon
                    height: Theme.dockIcon

                    Image {
                        id: icon
                        anchors.fill: parent
                        source: slot.entry ? Quickshell.iconPath(slot.entry.icon, "application-x-executable") : ""
                        sourceSize: Qt.size(Theme.dockIcon * 2, Theme.dockIcon * 2)   // scale 2 panel
                        smooth: true
                        scale: tap.pressed ? 0.85 : 1
                        Behavior on scale { NumberAnimation { duration: Theme.animFast; easing.type: Easing.OutCubic } }
                    }

                    TapHandler {
                        id: tap
                        onTapped: { if (slot.entry) slot.entry.execute(); root.hide() }
                    }
                }
            }
        }
    }
}
