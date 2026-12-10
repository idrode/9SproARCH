import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import QtQuick

// Android-like dock: a row of app icons at the bottom of the screen.
// A tap opens the app on the workspace shown; a long press picks the icon
// up: along the dock to move it, out of it to remove it. Apps come in from
// the app drawer the same way (DockApps.qml: the list and the drag).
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
    // Gestures.qml: a swipe up that starts on the dock is the bottom edge's
    // (overview, or up then sideways to walk the windows), not a tap.
    property var gestures: null
    readonly property int swipeStart: 12    // px up that make it a swipe
    readonly property bool pinned: !floating && Status.dockPinned
    // The home dock only on an empty workspace: behind tiled windows it
    // would peek through the gaps between them.
    readonly property bool workspaceEmpty: {
        const ws = Hyprland.focusedWorkspace
        return !ws || !ws.toplevels || ws.toplevels.values.length === 0
    }
    // dockShown, not dockPinned: shows once the window has made room,
    // hides before the room is given back (Status.qml)
    // an icon on its way here from the drawer brings the dock up too
    property bool shown: !floating && (workspaceEmpty || Status.dockShown
                                       || (DockApps.showing && DockApps.host === root))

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
    Timer { id: hideTimer; interval: 4000; onTriggered: root.hosting ? restart() : root.hide() }

    // ── Places ──────────────────────────────────────────────────────────
    // While an icon is dragged (hosting) its place is left empty at the
    // target, or closed up when it is outside.
    readonly property bool hosting: DockApps.active && DockApps.host === root
    readonly property int count: hosting ? DockApps.others + (DockApps.over ? 1 : 0) : DockApps.ids.length
    function pitch(c) {
        const w = Math.min(Theme.dockMaxWidth, root.width - 24) - 2 * Theme.dockPad
        return Math.min(Theme.dockPitch, w / Math.max(1, c))
    }
    function plateWidth(c) { return Math.max(Theme.dockHeight, c * pitch(c) + 2 * Theme.dockPad) }
    function place(index) {
        if (!hosting) return index
        if (index === DockApps.from) return DockApps.target
        const k = DockApps.from >= 0 && index > DockApps.from ? index - 1 : index
        return DockApps.over && k >= DockApps.target ? k + 1 : k
    }
    // this window on the screen: both docks end at the bottom bar's top
    readonly property real originY: screen ? screen.height - Theme.navHeight - height : 0
    // the place under a screen point, -1 off the dock (some margin above)
    function slotAt(gx, gy) {
        const c = DockApps.others + 1, w = plateWidth(c), px = (width - w) / 2
        const top = originY + plate.y
        if (gy < top - 34 || gx < px - 30 || gx > px + w + 30) return -1
        return Math.max(0, Math.min(c - 1, Math.floor((gx - px - Theme.dockPad) / pitch(c))))
    }
    function slotCentre(t) {
        const c = DockApps.others + 1
        return Qt.point((width - plateWidth(c)) / 2 + Theme.dockPad + (t + 0.5) * pitch(c),
                        originY + plate.y + Theme.dockHeight / 2)
    }

    WlrLayershell.namespace: floating ? "nx769j-dock-floating" : "nx769j-dock"
    TouchLog { name: floating ? "nx769j-dock-floating" : "nx769j-dock" }   // press log (TouchLog.qml)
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
    Item { id: hitArea; x: plate.x; y: plate.y; width: plate.width
           height: root.height - plate.y }   // down to the bottom bar: no dead gap under the plate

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
    Component.onCompleted: {
        plate.p = shown ? 1 : 0
        if (!floating) DockApps.homeDock = root
    }

    // A touch on the dock that may become a swipe. moved(): true once it is one.
    component Swipe: QtObject {
        property bool on: false         // it is a swipe (kept until the next press)
        property bool still: true       // has not left the place of the press
        property point from
        function press(p) { on = false; still = true; from = p }
        function moved(p) {
            const dx = p.x - from.x, up = from.y - p.y
            if (Math.hypot(dx, up) > root.swipeStart) still = false
            if (!on && root.gestures && up > root.swipeStart) { on = true; root.gestures.swipeBegin() }
            if (on) root.gestures.swipeMove(dx, up)
            return on
        }
        function release() { if (on) root.gestures.swipeEnd() }
        function cancel()  { if (on) root.gestures.swipeCancel() }
    }

    // The plate's margins and the gap under it: only the swipe.
    MouseArea {
        anchors.fill: hitArea
        enabled: !root.floating
        preventStealing: true
        Swipe { id: gapSwipe }
        onPressed: m => gapSwipe.press(Qt.point(m.x, m.y))
        onPositionChanged: m => gapSwipe.moved(Qt.point(m.x, m.y))
        onReleased: gapSwipe.release()
        onCanceled: gapSwipe.cancel()
    }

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
        width: root.plateWidth(root.count)
        Behavior on width { enabled: root.hosting; NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
        radius: height / 2
        color: "#000000"            // the island's black, no border

        Item {
            anchors.fill: parent

            Repeater {
                // ScriptModel: a change of order moves the icons, it does not
                // make them again (the one held keeps its touch)
                model: ScriptModel { values: DockApps.ids }

                Item {
                    id: slot
                    required property string modelData
                    required property int index
                    readonly property bool dragged: root.hosting && DockApps.moved && DockApps.appId === modelData
                    readonly property real cell: root.pitch(root.count)
                    // staggered entrance, like the island's cards: fade in and
                    // drop the last few px, each icon a little later
                    readonly property real inP: Math.max(0, Math.min(1, (plate.p - 0.2 - index * 0.06) / 0.35))
                    opacity: dragged ? 0 : inP      // dragged: DockDragLayer draws it
                    transform: Translate { y: 10 * (1 - slot.inP) }
                    readonly property var entry: {
                        DesktopEntries.applications.values.length;
                        return DesktopEntries.byId(modelData);
                    }
                    width: cell
                    height: plate.height
                    x: Theme.dockPad + root.place(index) * cell
                    Behavior on x { enabled: root.hosting; NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }

                    Image {
                        id: icon
                        anchors.centerIn: parent
                        width: Math.min(Theme.dockIcon, slot.cell - 8); height: width
                        source: slot.entry ? Quickshell.iconPath(slot.entry.icon, "application-x-executable") : ""
                        sourceSize: Qt.size(Theme.dockIcon * 2, Theme.dockIcon * 2)   // scale 2 panel
                        smooth: true
                        scale: touch.held ? 1.15 : touch.pressed ? 0.85 : 1
                        Behavior on scale { NumberAnimation { duration: Theme.animFast; easing.type: Easing.OutCubic } }
                    }

                    MouseArea {
                        id: touch
                        anchors.fill: parent
                        property bool held: false
                        pressAndHoldInterval: 380
                        preventStealing: true
                        function at(m) { const p = mapToItem(null, m.x, m.y); return Qt.point(p.x, p.y + root.originY) }
                        Swipe { id: swipe }
                        onPressed: m => swipe.press(at(m))
                        onPressAndHold: m => {
                            if (!swipe.still) return    // moving: a slow swipe, not a hold
                            const p = at(m); held = true; DockApps.begin(slot.modelData, root, p.x, p.y) }
                        onPositionChanged: m => { const p = at(m); if (held) DockApps.move(p.x, p.y); else swipe.moved(p) }
                        onReleased: { if (held) DockApps.end(); else swipe.release(); held = false }
                        onCanceled: { if (held) DockApps.cancel(); else swipe.cancel(); held = false }
                        onClicked: { if (swipe.on) return; if (slot.entry) slot.entry.execute(); root.hide() }
                    }
                }
            }
        }
    }
}
