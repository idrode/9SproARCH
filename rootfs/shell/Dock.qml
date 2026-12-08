import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import QtQuick

// Android-like dock: a row of app icons at the bottom of the screen.
// A tap opens the app on the workspace shown.
//
//   floating: false .. shown only on an empty workspace (the "home"
//                      gesture goes to one); hidden while there are windows.
//   floating: true ... over the apps (Android 12L transient taskbar): a
//                      short swipe up from the bottom bar shows it
//                      (Gestures.qml); an app launch, a tap outside or a
//                      few seconds untouched hide it. Closed, it takes no
//                      input at all.
//   pinned ........... the home dock with Status.dockPinned: shown on every
//                      workspace, on top of the bottom bar, which then also
//                      reserves the dock's height (NavBar.qml), so the
//                      tiled windows shrink above it instead of
//                      covering it. Two fingers up on an app (lower half)
//                      pin it, two fingers down unpin it (plugin event phonetouch>>dock,
//                      down|up; not with an app fullscreen). A second
//                      two fingers up hides the status bar and the island
//                      Status.dockStep: the swipe acts on the half where
//                      it starts: lower half up / down = dock shown /
//                      hidden; upper half up / down = status bar and
//                      island hidden / shown (Status.barHidden).
PanelWindow {
    id: root

    property bool floating: false
    readonly property bool pinned: !floating && Status.dockPinned
    // The home dock only on an empty workspace: behind tiled windows it
    // would peek through the gaps between them.
    readonly property bool workspaceEmpty: {
        const ws = Hyprland.focusedWorkspace
        return !ws || !ws.toplevels || ws.toplevels.values.length === 0
    }
    // dockShown, not dockPinned: shows once the window has made room,
    // hides before the room is given back (Status.qml)
    property bool shown: !floating && (workspaceEmpty || Status.dockShown)

    Connections {
        target: Hyprland
        enabled: !root.floating
        function onRawEvent(event) {
            if (event.name !== "phonetouch")
                return
            const d = event.data.split(",")
            if (d[0] === "dock")
                Status.dockStep(d[1] === "up", d[2] === "low")   // see Status.dockStep
        }
    }
    function show() { shown = true; hideTimer.restart() }
    function hide() { if (floating) shown = false }
    Timer { id: hideTimer; interval: 4000; onTriggered: root.hide() }

    // Desktop entry ids (/usr/share/applications/<id>.desktop), left to right.
    property var apps: [
        "org.gnome.Calls",       // llamadas
        "sm.puri.Chatty",        // SMS
        "droidloom-36f590886c41d1c5d8c8dab319762dd3",   // Telegram para Android (Droidloom)
        "droidloom-f4f9bb365ee1c8a24aa94a12a2b0354c",   // Firefox para Android (Droidloom)
        "kitty",
        "nx769j-github",         // GitHub CLI en kitty
    ]

    WlrLayershell.namespace: floating ? "nx769j-dock-floating" : "nx769j-dock"
    // Top, not Bottom: Hyprland gives touches only to Top / Overlay layers
    // (and windows), so on Bottom the icons never got a tap. Hidden, the
    // home dock takes no input (mask) and draws nothing, so it never covers
    // an app.
    WlrLayershell.layer: floating ? WlrLayer.Overlay : WlrLayer.Top
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    // Pinned: the room is reserved by NavBar.qml (one zone, so Hyprland
    // keeps the bar at the very bottom); the dock just sits on the bar.
    // No exclusiveZone here: setting it (even 0) turns the mode back to
    // Normal, and the dock is pushed above the bar's whole reserved zone,
    // behind the windows.
    exclusionMode: ExclusionMode.Ignore
    // Floating: the whole screen (above the bottom bar), so a tap outside
    // the dock can hide it; no input at all while hidden.
    anchors { bottom: true; left: true; right: true; top: floating }
    margins.bottom: Theme.navHeight   // on top of the bottom bar
    implicitHeight: Theme.dockHeight + Theme.dockMargin
    color: "transparent"
    // hitArea, not plate: the plate's Scale animation is not part of its
    // geometry, and a Region taken while it was still small stayed small
    // (only the middle of the dock took taps).
    mask: Region { item: !root.shown ? nothing : root.floating ? outside : hitArea }
    Item { id: nothing; width: 0; height: 0 }
    Item { id: hitArea; x: plate.x; y: plate.y; width: plate.width; height: plate.height }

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

    // Opens like the island's card: a spring from a small pill (spring 3.2,
    // damping 0.3, so it bounces a little past full size), the icons coming
    // in one after another; closes eased (Island.qml's springOpen / close).
    SpringAnimation { id: openAnim; target: plate; property: "p"; to: 1
                      spring: 5.0; damping: 0.3; mass: 1; epsilon: 0.002 }
    NumberAnimation { id: closeAnim; target: plate; property: "p"; to: 0
                      duration: 220; easing.type: Easing.OutCubic }
    onShownChanged: {
        if (shown) { closeAnim.stop(); openAnim.start() }
        else       { openAnim.stop(); closeAnim.start() }
    }
    Component.onCompleted: plate.p = shown ? 1 : 0

    Rectangle {
        id: plate
        property real p: 0          // 0 hidden .. 1 open (past 1 while bouncing)
        anchors.horizontalCenter: parent.horizontalCenter
        y: !root.floating ? 0 : root.height - Theme.dockHeight - Theme.dockMargin
        visible: p > 0.001
        opacity: Math.min(1, p * 2.5)
        transform: Scale {
            origin.x: plate.width / 2
            origin.y: plate.height    // grows up from the bottom bar
            xScale: 0.35 + 0.65 * plate.p
            yScale: 0.55 + 0.45 * plate.p
        }
        height: Theme.dockHeight
        width: row.implicitWidth + 2 * Theme.dockPad
        radius: height / 2
        color: "#000000"            // the island's black, no border

        Row {
            id: row
            anchors.centerIn: parent
            spacing: Theme.dockSpacing

            Repeater {
                model: root.apps

                Item {
                    id: slot
                    required property string modelData
                    required property int index
                    // staggered entrance, like the island's cards: fade in and
                    // drop the last few px, each icon a little later
                    readonly property real inP: Math.max(0, Math.min(1, (plate.p - 0.2 - index * 0.07) / 0.35))
                    opacity: inP
                    transform: Translate { y: 10 * (1 - slot.inP) }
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
