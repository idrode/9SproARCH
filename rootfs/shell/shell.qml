// Phone shell for the RedMagic 9S Pro (Quickshell on Hyprland).
// Deployed to ~/.config/quickshell/ and started by Hyprland (nx769j.lua).
import Quickshell
import Quickshell.Io
import QtQuick

ShellRoot {
    // a call in progress: no sleep, proximity sensor turns the screen off at the ear (InCall.qml)
    readonly property bool inCall: InCall.active

    // qs ipc call theme set negro|neo|noctara|tarjeta, qs ipc call theme get  (Theme.qml)
    IpcHandler {
        target: "theme"
        function set(name: string) { Theme.setTheme(Theme.valid(name)) }
        function get(): string { return Theme.name }
        function side(): void { Theme.setSide(!Theme.sideOpen) }      // "noctara": folds / unfolds its bar
    }

    Variants {
        model: Quickshell.screens
        Scope {
            id: perScreen
            required property var modelData
            StatusBar { screen: perScreen.modelData }
            Wallpaper { screen: perScreen.modelData; locked: island.locked }   // at the bottom, under everything
            Home { id: homeScreen; screen: perScreen.modelData; drawer: drawer; panel: perScreen.quickPanel }   // apps and folders over the wallpaper
            Island { id: island; screen: perScreen.modelData }
            SideBar { screen: perScreen.modelData; island: island; panel: perScreen.quickPanel; drawer: drawer; gestures: gestures }     // "noctara": on the left or on top
            QuickPanelCard { id: cardPanel; screen: perScreen.modelData; off: false }     // the three themes
            readonly property var quickPanel: cardPanel
            AppDrawer { id: drawer; screen: perScreen.modelData }
            SelectionMenu { screen: perScreen.modelData }
            SelectionHandles { screen: perScreen.modelData }
            NavBar { screen: perScreen.modelData }
            Dock { screen: perScreen.modelData; gestures: gestures; sheet: dockSheet }
            Dock { id: floatingDock; screen: perScreen.modelData; floating: true; gestures: gestures; sheet: dockSheet }
            DockMoreSheet { id: dockSheet; screen: perScreen.modelData }     // which apps the dock shows sideways
            DockDragLayer { screen: perScreen.modelData }   // an icon on its way to / from the dock
            Recents { id: recents; screen: perScreen.modelData }
            // Last: on top of the other overlays (only its edge strips take input).
            Gestures { id: gestures; screen: perScreen.modelData; island: island; panel: perScreen.quickPanel; drawer: drawer; recents: recents; dock: floatingDock }
            ScreenTranslate { screen: perScreen.modelData }     // the screen translated, over the gestures too
            RecordArea { screen: perScreen.modelData }      // choosing what to record, over the gestures
            // the volume bar on the right edge (hardware keys)
            VolumeOsd { screen: perScreen.modelData }
            // a calendar alarm ringing (Events.qml): over everything
            AlarmRinger { screen: perScreen.modelData }
            // notifications: a banner under the island; an incoming call full screen (Notifs.qml)
            NotifBanner { screen: perScreen.modelData }
            CallRinger { screen: perScreen.modelData }
            // over the front camera, under the panel, while it is in use
            CameraCover { screen: perScreen.modelData }

            // qs ipc call gestures home|back|recents|overview|dock|pin|unpin|up|down|upLow|downLow
            IpcHandler {
                target: "gestures"
                function overview() { gestures.overview() }
                function home()    { gestures.home() }
                function minimise() { gestures.minimise() }
                function back()    { gestures.back() }
                function recents() { gestures.showRecents() }
                function dock()    { gestures.showDock() }
                function pin()     { Status.dockPinned = true }    // apps + dock side by side
                function unpin()   { Status.dockPinned = false }
                function up()      { Status.dockStep(true, false) }  // two fingers up, upper half: no bar
                function down()    { Status.dockStep(false, false) } // two fingers down, upper half: bar back
                function upLow()   { Status.dockStep(true, true) }   // two fingers up, lower half: dock
                function downLow() { Status.dockStep(false, true) }  // two fingers down, lower half: no dock
            }

            // qs ipc call panel toggle|open|close|wifi|bluetooth|tailscale|settings|hyprland|page <name>  (quick settings)
            IpcHandler {
                target: "panel"
                function toggle() { perScreen.quickPanel.toggle() }
                function open()   { perScreen.quickPanel.open() }
                function full()   { perScreen.quickPanel.openFull() }
                function close()  { perScreen.quickPanel.close() }
                function wifi()   { perScreen.quickPanel.openWifi() }
                function sound()  { cardPanel.openSound() }
                function power()  { cardPanel.openPower() }
                function bluetooth() { perScreen.quickPanel.openBluetooth() }
                function tailscale() { perScreen.quickPanel.openTailscale() }
                function settings() { perScreen.quickPanel.openSettings() }
                function hyprland() { perScreen.quickPanel.openSettings("hyprland") }
                function page(name: string) { perScreen.quickPanel.openSettings(name) }     // SettingsPanel.qml, pages: screen, sound, windows...
            }

            // qs ipc call drawer toggle|open|close  (app drawer)
            IpcHandler {
                target: "drawer"
                function toggle() { drawer.toggle() }
                function open()   { drawer.open() }
                function close()  { drawer.close() }
                // qs ipc call drawer state  (debug: what is open)
                function state(): string {
                    return "drawer " + drawer.progress + " panel " + perScreen.quickPanel.progress + " island " + island.expanded
                         + " recents " + recents.shown + " suspended " + gestures.suspended
                }
            }

            // qs ipc call home open <i>|close  (a folder of the home screen, Home.qml)
            IpcHandler {
                target: "home"
                function open(i: int) { homeScreen.openFolder(i) }
                function close()      { homeScreen.closeFolder() }
                function debug(): string { return homeScreen.debugMinis() }
                function widget()     { homeScreen.newWidget(null) }      // the sheet to make one
                function resync(): string { homeScreen._resyncAll(); return homeScreen.debugMinis() }
                function page(i: int) { homeScreen.goPage(Math.min(i, homeScreen.pages - 1)) }     // 0: the first
            }

            // qs ipc call island toggle|open|close  (tests, future gestures)
            IpcHandler {
                target: "island"
                function lock()   { island.locked = true }
                function leaving() { island.leave() }      // the lock screen starts to go
                function toggle() { island.toggle() }
                function open()   { island.open() }
                function close()  { island.close() }
                function player() { island.openMini() }     // the song's small player
                function wallpapers() { island.openWallpapers() }
                function page(i: int) { island.openPage(i) }    // 0 system, 1 notices, 2 GitHub, 3... wallpapers
                function calendar() { island.openCalendar() }     // out of the clock (ClockCard.qml)
                function pull(px: int) { if (!island.dragging) island.dragStart(); island.dragMove(px, 0) }     // tests: a finger that has gone px
                function drop() { island.dragEnd() }
                function notices() { island.openNotices() }
                function github() { island.openGitHub() }
            }
        }
    }
}
