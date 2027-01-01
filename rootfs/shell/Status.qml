pragma Singleton

import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Bluetooth
import Quickshell.Services.UPower
import Quickshell.Services.Pipewire
import QtQuick

// Phone state shared by the status bar and the island: clock, wifi, mobile
// network, battery, Bluetooth, volume and brightness, plus the actions that
// change them.
Singleton {
    id: root

    // How far the quick settings are pulled down (0..1, QuickPanel.qml):
    // the status bar and the island fade out as it comes, not to overlap.
    property real quickPanel: 0
    // the island is open: the bar's pull zones step aside (its card reaches
    // into the bar's height, e.g. the calendar's month arrows)
    property bool islandOpen: false
    // two fingers down on an app: the home dock stays at the bottom and
    // reserves its room, so the windows shrink above it (Dock.qml)
    property bool dockPinned: false
    // second two-finger swipe up with the dock pinned: the status bar and
    // the island go away and the windows grow into their room
    // (StatusBar.qml, Island.qml). Independent of dockPinned.
    property bool barHidden: false
    // 0 hidden .. 1 shown (past 1 while bouncing): the island's and the
    // status bar's show / hide animation, the dock's (Dock.qml openAnim):
    // a spring in, eased out. Not bound to barHidden: a binding would jump
    // to the end before the animation starts.
    property real barShow: 1
    SpringAnimation { id: barShowAnim; target: root; property: "barShow"; to: 1
                      spring: 5.0; damping: 0.3; mass: 1; epsilon: 0.002 }
    NumberAnimation { id: barHideAnim; target: root; property: "barShow"; to: 0
                      duration: 220; easing.type: Easing.OutCubic }   // a bit faster than Theme.animShrink (300)
    // Together, not one after the other: the room the bar / dock reserve
    // (barZoneP, dockZoneP: 0..1, the exclusive zones in StatusBar.qml and
    // NavBar.qml) is animated too, so the window grows into the space the
    // island / dock leave as they shrink, and shrinks as they grow. A small
    // lead keeps them apart: hiding, the island / dock start first and the
    // room follows zoneLag ms later; showing, the room opens first and they
    // spring in showLag ms later.
    // hiding: the window starts with the island / dock (Hyprland's window
    // spring already trails a little: enough margin); 45 ms made it lag
    readonly property int zoneLag: 0
    readonly property int showLag: 80
    readonly property int zoneMs: 220
    property real barZoneP: 1
    property real dockZoneP: 0
    property bool dockShown: false          // Dock.qml draws it
    SequentialAnimation {
        id: barZoneHide
        PauseAnimation { duration: root.zoneLag }
        NumberAnimation { target: root; property: "barZoneP"; to: 0; duration: root.zoneMs; easing.type: Easing.OutCubic }
    }
    // The status bar's clock and icons fade on their own, eased in and out,
    // over the time the window takes to move into / out of their place
    // (StatusBar.qml); barShow (the island's spring) was too abrupt for text.
    property real barFade: 1
    NumberAnimation { id: barFadeOut; target: root; property: "barFade"; to: 0
                      duration: 260; easing.type: Easing.InOutSine }
    NumberAnimation { id: barFadeIn; target: root; property: "barFade"; to: 1
                      duration: 320; easing.type: Easing.InOutSine }
    NumberAnimation { id: barZoneShow; target: root; property: "barZoneP"; to: 1
                      duration: root.zoneMs; easing.type: Easing.OutCubic }
    Timer { id: barShowLater; interval: root.showLag
            onTriggered: if (!root.barHidden) { barHideAnim.stop(); barShowAnim.restart() } }
    onBarHiddenChanged: {
        if (barHidden) {
            barShowLater.stop(); barShowAnim.stop(); barZoneShow.stop()
            barHideAnim.restart(); barZoneHide.restart()
            barFadeIn.stop(); barFadeOut.restart()
        } else {
            barHideAnim.stop(); barZoneHide.stop()
            barZoneShow.restart(); barShowLater.restart()
            barFadeOut.stop(); barFadeIn.restart()
        }
    }

    SequentialAnimation {
        id: dockZoneHide
        PauseAnimation { duration: root.zoneLag }
        NumberAnimation { target: root; property: "dockZoneP"; to: 0; duration: root.zoneMs; easing.type: Easing.OutCubic }
    }
    NumberAnimation { id: dockZoneShow; target: root; property: "dockZoneP"; to: 1
                      duration: root.zoneMs; easing.type: Easing.OutCubic }
    Timer { id: dockShowLater; interval: root.showLag
            onTriggered: if (root.dockPinned) root.dockShown = true }
    onDockPinnedChanged: {
        if (!dockPinned) {
            dockShowLater.stop(); dockZoneShow.stop()
            dockShown = false; dockZoneHide.restart()
        } else {
            dockZoneHide.stop()
            dockZoneShow.restart(); dockShowLater.restart()
        }
    }
    // Two fingers up / down (plugin event phonetouch>>dock,up|down,low|high;
    // low = started in the lower half of the screen). Each half acts on its
    // own edge of the window:
    //   upper half: up hides the status bar + island, down brings them back
    //   lower half: up shows the dock, down hides it
    function dockStep(up, low) {
        if (low) dockPinned = up
        else barHidden = up
    }
    // A window closed (three fingers down) while the bar is hidden: the
    // status bar and the island come back, same animation as two fingers
    // down, so the next app opens below them (user request).
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name === "closewindow" && root.barHidden)
                root.barHidden = false
            // Infinite Fusion opens with the bar and the island hidden, so
            // it has the whole screen (user request); they come back on close
            else if (event.name === "openwindow"
                     && event.data.split(",")[2] === "Game-arm64")
                root.barHidden = true
        }
    }
    readonly property real barOpacity: 1 - Math.min(1, quickPanel / 0.4)

    // ── Where an app opens ──────────────────────────────────────────────
    // Called before opening any app (dock, home screen, drawer, widgets).
    // On an empty workspace reached by the overview or two fingers: back to
    // the last one used that has windows, so the app goes to the right of
    // the one there. The corner swipe (Gestures.home) is how the user asks
    // for a new workspace: apps open in it, and it is then the last used.
    property var usedWorkspaces: []     // ids, the last one shown first
    property int ownWorkspace: -1       // the one shown, if apps stay in it though empty
    property bool newAsked: false
    function hasWindows(ws) { return !!(ws && ws.toplevels && ws.toplevels.values.length > 0) }
    function newWorkspace() {
        endJoin()
        newAsked = true
        newAskedEnd.restart()
        // already on the first empty one: no workspace event will come
        const now = Hyprland.focusedWorkspace
        if (now && !hasWindows(now)) ownWorkspace = now.id
        Hyprland.dispatch('hl.dsp.focus({ workspace = "empty" })')
    }
    Timer { id: newAskedEnd; interval: 1000; onTriggered: root.newAsked = false }
    // Minimised: home, on an empty workspace the user did not ask for as
    // such: the next app joins the others (joinWindows)
    function goHome() {
        endJoin()
        newAsked = false
        ownWorkspace = -1
        // the plugin's: without the old workspace fading behind the picture
        askHyprland("homenow")
    }
    // What hyprctl does, without starting a process: that took the shell
    // some frames, right in the middle of a gesture.
    function askHyprland(command) {
        hyprSocket.connected = false
        hyprSocket.request = command
        hyprSocket.connected = true
    }
    Socket {
        id: hyprSocket
        property string request: ""
        path: Hyprland.requestSocketPath
        onConnectedChanged: if (connected && request !== "") { write(request); flush(); request = "" }
    }
    // the workspace with apps shown most recently, -1 with none open
    function lastAppWorkspace() {
        const all = Hyprland.workspaces.values.filter(w => w.id > 0 && hasWindows(w))
        const rank = w => { const i = usedWorkspaces.indexOf(w.id); return i < 0 ? 1000 + w.id : i }
        all.sort((a, b) => rank(a) - rank(b))
        return all.length ? all[0].id : -1
    }
    function sawWorkspace(id) {
        if (!(id > 0)) return
        usedWorkspaces = [id].concat(usedWorkspaces.filter(i => i !== id)).slice(0, 20)
        ownWorkspace = newAsked || hasWindows(Hyprland.workspaces.values.find(w => w.id === id)) ? id : -1
        newAsked = false
    }
    // The home screen stays until the app has its window: a rule, on only
    // meanwhile, opens it in that workspace (which then comes into view), at
    // the right end. An app that opens no new window, or takes long: to the
    // workspace all the same.
    property int joining: -1
    function joinWindows() {
        const now = Hyprland.focusedWorkspace
        if (!now || hasWindows(now) || now.id === ownWorkspace) return
        const id = lastAppWorkspace()
        if (id <= 0) return                     // nothing open anywhere: here
        joining = id
        Quickshell.execDetached(["hyprctl", "eval", 'nx769j_join = hl.window_rule({ name = "nx769j-join", match = { class = ".*" }, workspace = "'
                                 + id + '" }); nx769j_join:set_enabled(true)'])
        joinLate.restart()
    }
    function endJoin() {
        if (joining < 0) return
        joining = -1
        joinLate.stop()
        Quickshell.execDetached(["hyprctl", "eval", "if nx769j_join then nx769j_join:set_enabled(false) end"])
    }
    Timer {
        id: joinLate; interval: 2500
        onTriggered: {
            const id = root.joining
            root.endJoin()
            if (id > 0 && !root.hasWindows(Hyprland.focusedWorkspace))
                Hyprland.dispatch('hl.dsp.focus({ workspace = ' + id + ' })')
        }
    }
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name === "openwindow" || (event.name === "workspacev2" && parseInt(event.data) !== root.joining)) root.endJoin()
            if (event.name === "workspacev2") root.sawWorkspace(parseInt(event.data))
            // a window opened here: closing it does not send the next one away
            else if (event.name === "openwindow" && Hyprland.focusedWorkspace
                     && event.data.split(",")[1] === Hyprland.focusedWorkspace.name)
                root.ownWorkspace = Hyprland.focusedWorkspace.id
        }
    }

    // ── Closing apps ────────────────────────────────────────────────────
    // The workspace shown loses its last window and others have apps: to the
    // one used most recently. No window left anywhere: out of the overview,
    // to the home screen. A moment's wait: some apps swap one window for
    // another as they start
    readonly property var shownCount: {
        const ws = Hyprland.focusedWorkspace
        return ws && ws.toplevels ? [ws.id, ws.toplevels.values.length] : [-1, 0]
    }
    property var lastShown: [-1, 0]
    property int openCount: Hyprland.toplevels.values.length
    property int lastOpen: 0
    onShownCountChanged: {
        const was = lastShown
        lastShown = shownCount
        if (shownCount[0] === was[0] && was[1] > 0 && shownCount[1] === 0) emptied.restart()
    }
    onOpenCountChanged: {
        if (lastOpen > 0 && openCount === 0) emptied.restart()
        lastOpen = openCount
    }
    Timer {
        id: emptied; interval: 250
        onTriggered: {
            if (hasWindows(Hyprland.focusedWorkspace)) return
            const id = lastAppWorkspace()
            if (id > 0) { Hyprland.dispatch('hl.dsp.focus({ workspace = ' + id + ' })'); return }
            Hyprland.dispatch('hl.plugin.scrolloverview.overview("off all")')
            Hyprland.dispatch('hl.dsp.focus({ workspace = 1 })')
            if (DockApps.home) DockApps.home.goPage(0)
        }
    }

    // ── Clock ───────────────────────────────────────────────────────────
    SystemClock { id: clock; precision: SystemClock.Minutes }
    readonly property date now: clock.date

    // ── Wifi and mobile network (nx769j-radio-status) ───────────────────
    property var wifi: null      // { ssid, dbm } or null
    property var cell: null      // { state, tech, quality, operator, roaming } or null
    Process {
        id: radio
        running: true
        command: ["nx769j-radio-status"]
        stdout: SplitParser {
            onRead: line => {
                try {
                    const d = JSON.parse(line)
                    root.wifi = d.wifi
                    root.cell = d.cell
                } catch (e) {}
            }
        }
        onExited: radioRestart.start()
    }
    Timer { id: radioRestart; interval: 3000; onTriggered: radio.running = true }

    // iwd's own view of the radio, so the tile shows "off" and not just
    // "not connected".
    property bool wifiPowered: true
    Process {
        id: wifiQuery
        command: ["sh", "-c", "iwctl device wlan0 show | grep -q 'Powered *on'"]
        onExited: code => root.wifiPowered = (code === 0)
    }
    function refreshWifi() { wifiQuery.running = true }
    function setWifi(on) {
        root.wifiPowered = on
        Quickshell.execDetached(["iwctl", "device", "wlan0", "set-property", "Powered", on ? "on" : "off"])
    }

    // ── Mobile data switch (nx769j-mobile-data, root) ──────────────────
    // "on" / "off" into its FIFO; it keeps the choice in the file read here.
    // Off only drops the data connection: the modem stays on the network.
    property bool dataSwitch: false      // the service has the switch
    property bool dataOn: false
    FileView {
        id: dataState
        path: "/var/lib/nx769j-mobile-data/switch"
        watchChanges: true                // also when the service changes it
        onFileChanged: reload()
        onLoaded: { root.dataSwitch = true; root.dataOn = text().trim() !== "off" }
        onLoadFailed: root.dataSwitch = false
    }
    function refreshData() { dataState.reload() }
    Process {
        id: dataSet
        stderr: StdioCollector { onStreamFinished: if (text.trim() !== "") console.warn("mobile data:", text.trim()) }
        onExited: code => { if (code !== 0) root.refreshData() }
    }
    function setData(on) {
        if (!dataSwitch || dataSet.running) return
        root.dataOn = on
        // timeout: opening the FIFO waits for ever with the service stopped
        dataSet.command = ["timeout", "3", "sh", "-c",
            "c=/run/nx769j-mobile-data.ctl; [ -p $c ] || { echo no switch >&2; exit 1; }; echo " + (on ? "on" : "off") + " > $c"]
        dataSet.running = true
    }

    // ── Battery ─────────────────────────────────────────────────────────
    readonly property var battery: UPower.displayDevice
    // Quickshell gives 0..1; be tolerant of 0..100.
    readonly property int batteryPct: {
        const p = battery ? battery.percentage : 0
        return Math.round(p <= 1 ? p * 100 : p)
    }
    readonly property bool charging: battery !== null
        && (battery.state === UPowerDeviceState.Charging
            || battery.state === UPowerDeviceState.FullyCharged)

    // ── Bluetooth ───────────────────────────────────────────────────────
    readonly property var btAdapter: Bluetooth.defaultAdapter
    readonly property bool btOn: btAdapter ? btAdapter.enabled : false
    readonly property var btDevice: Bluetooth.devices.values.find(d => d.connected) ?? null
    function setBluetooth(on) { if (btAdapter) btAdapter.enabled = on }

    // ── Volume (PipeWire) ───────────────────────────────────────────────
    readonly property var sink: Pipewire.defaultAudioSink
    PwObjectTracker { objects: [root.sink] }
    readonly property real volume: sink && sink.audio ? sink.audio.volume : 0
    readonly property bool muted: sink && sink.audio ? sink.audio.muted : false
    function setVolume(v) {
        if (!sink || !sink.audio) return
        sink.audio.muted = false
        sink.audio.volume = Math.max(0, Math.min(1, v))
    }
    function toggleMute() { if (sink && sink.audio) sink.audio.muted = !sink.audio.muted }

    // ── Microphone (PipeWire default source) ───────────────────────────
    readonly property var source: Pipewire.defaultAudioSource
    PwObjectTracker { objects: [root.source] }
    readonly property bool micMuted: source && source.audio ? source.audio.muted : true
    function setMicMuted(m) { if (source && source.audio) source.audio.muted = m }

    // ── USB link to the laptop (gadget NCM, usb0) ──────────────────────
    // Up when a cable to a host is in: SSH over it (nx769j-usb-gadget).
    property bool usbLinked: false
    FileView {
        id: usbState
        path: "/sys/class/net/usb0/operstate"
        onLoaded: root.usbLinked = text().trim() === "up"
        onLoadFailed: root.usbLinked = false
    }
    function refreshUsb() { usbState.reload() }
    // copies "ssh user@address" for the laptop (address of usb0)
    function copyUsbSsh() {
        Quickshell.execDetached(["sh", "-c",
            "a=$(ip -o addr show dev usb0 scope global | awk '{split($4,x,\"/\"); print x[1]; exit}');"
            + " [ -z \"$a\" ] && a=$(ip -o -6 addr show dev usb0 scope link | awk '{split($4,x,\"/\"); print x[1] \"%usb0\"; exit}');"
            + " [ -n \"$a\" ] && printf 'ssh %s@%s' \"$USER\" \"$a\" | wl-copy"])
    }

    // ── Tailscale (only if installed) ──────────────────────────────────
    property bool tailscaleInstalled: false
    property bool tailscaleUp: false
    Process {
        id: tsQuery
        command: ["sh", "-c", "command -v tailscale >/dev/null || exit 2; tailscale status >/dev/null 2>&1"]
        onExited: code => { root.tailscaleInstalled = code !== 2; root.tailscaleUp = code === 0 }
    }
    // The status bar shows it (BarIcons.qml): checked at start and every
    // 10 s (timers do not run while suspended), so a `tailscale up / down`
    // from a terminal shows too.
    Timer {
        interval: 10000; repeat: true; running: true; triggeredOnStart: true
        onTriggered: if (!tsQuery.running && !root.tailscaleConnecting) root.refreshTailscale()
    }
    // up / down, without root (the user is tailscaled's operator). Not logged
    // in, "up" would wait for ever: it gives up and the button goes off. "up"
    // without options keeps the settings it has; with any, it asks for them all.
    property bool tailscaleConnecting: false
    Process {
        id: tsSet
        stderr: StdioCollector { onStreamFinished: if (text.trim() !== "") console.warn("tailscale:", text.trim()) }
        onExited: code => {
            if (root.tailscaleConnecting && code === 0) root.tailscaleUp = true
            root.tailscaleConnecting = false
            root.refreshTailscale()
        }
    }
    function refreshTailscale() { tsQuery.running = true }
    function setTailscale(on) {
        if (tsSet.running) return
        root.tailscaleConnecting = on
        root.tailscaleUp = false
        tsSet.command = on ? ["timeout", "15", "tailscale", "up"] : ["tailscale", "down"]
        tsSet.running = true
    }

    // ── Brightness (brightnessctl, through logind) ──────────────────────
    property real brightness: 0.5
    Process {
        id: brightQuery
        command: ["brightnessctl", "-m", "-c", "backlight", "get"]
        // prints the raw value; the max comes from a second field below
        stdout: StdioCollector { onStreamFinished: root._rawBright = parseInt(text) }
    }
    Process {
        id: brightMax
        running: true
        command: ["brightnessctl", "-m", "-c", "backlight", "max"]
        stdout: StdioCollector { onStreamFinished: { root._maxBright = parseInt(text); brightQuery.running = true } }
    }
    property int _rawBright: 0
    property int _maxBright: 1
    on_RawBrightChanged: brightness = _rawBright / Math.max(1, _maxBright)
    function refreshBrightness() { brightQuery.running = true }
    // Slider moves send many values: apply the latest one at most every 40 ms.
    property real _pendingBright: -1
    Timer {
        id: brightApply
        interval: 40
        onTriggered: {
            if (root._pendingBright < 0) return
            const pct = Math.max(1, Math.round(root._pendingBright * 100))
            Quickshell.execDetached(["brightnessctl", "-q", "-c", "backlight", "set", pct + "%"])
            root._pendingBright = -1
        }
    }
    function setBrightness(v) {
        brightness = v
        _pendingBright = v
        if (!brightApply.running) brightApply.start()
    }

    // ── On-screen keyboard (wvkbd: SIGUSR1 hide, SIGUSR2 show) ──────────
    // wvkbd --auto also shows itself when a text field is tapped, so the
    // real state comes from the file it writes ("1" shown, "0" hidden).
    property bool keyboardShown: false
    function setKeyboard(on) {
        Quickshell.execDetached(["pkill", on ? "-USR2" : "-USR1", "-x", "wvkbd-mobintl"])
    }
    // Another app in front, the one in use closed, or another workspace: the
    // keyboard goes (it stayed if the new app had a text field in use) until
    // a text field is tapped again (user request). No window in front
    // (address "") does not count: the search of the app drawer does that.
    property string typingIn: ""        // address of the last window in front
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            let gone = false
            if (event.name === "activewindowv2") {
                if (event.data === "") return
                const last = root.typingIn
                root.typingIn = event.data
                gone = last !== "" && last !== event.data
            } else if (event.name === "closewindow") gone = event.data === root.typingIn
            else if (event.name === "workspacev2") gone = true
            if (gone && root.keyboardShown) root.setKeyboard(false)
        }
    }
    Component.onCompleted: if (typingIn === "" && Hyprland.activeToplevel) typingIn = Hyprland.activeToplevel.address
    FileView {
        id: kbdState
        path: Quickshell.env("XDG_RUNTIME_DIR") + "/wvkbd-visible"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: keyboardShown = text().trim() === "1"
    }

    // ── Wallpaper (Wallpaper.qml, picker in the island) ─────────────────
    // A file name in ~/Pictures/wallpapers, "" = none (black); kept across
    // reboots. Drawn by Quickshell itself, no hyprpaper.
    signal wallpapersAsked()        // the settings: show the picker (Island.qml)
    readonly property string wallDir: Quickshell.env("HOME") + "/Pictures/wallpapers"
    property string wallpaper: ""
    FileView {
        id: wallpaperFile
        watchChanges: true              // the Fondos app sets it too
        onFileChanged: reload()
        path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state")
              + "/nx769j-wallpaper" + (Theme.neo ? "-neo" : Theme.side ? "-noctara" : "")     // one for each theme
        onLoaded: root.wallpaper = text().trim()
        onLoadFailed: root.wallpaper = ""
    }
    function setWallpaper(name) {
        wallpaper = name
        wallpaperFile.setText(name + "\n")
    }

    // ── Screen rotation (nx769j-rotate) ─────────────────────────────────
    // Locked: the screen stays portrait. The flag is a file, so it
    // survives reboots; nx769j-rotate rereads it on SIGUSR1.
    readonly property string _rotLockFile: '"${XDG_STATE_HOME:-$HOME/.local/state}/nx769j-rotation-locked"'
    property bool rotationLocked: false
    Process {
        id: rotQuery
        running: true
        command: ["sh", "-c", "test -e " + root._rotLockFile]
        onExited: code => root.rotationLocked = (code === 0)
    }
    function refreshRotation() { rotQuery.running = true }
    function setRotationLocked(on) {
        root.rotationLocked = on
        Quickshell.execDetached(["sh", "-c",
            (on ? "mkdir -p \"${XDG_STATE_HOME:-$HOME/.local/state}\" && touch " : "rm -f ")
            + root._rotLockFile + "; pkill -USR1 -x nx769j-rotate"])
    }

    // ── Session ─────────────────────────────────────────────────────────
    function lock()     { Quickshell.execDetached(["nx769j-lock"]) }
    function reboot()   { Quickshell.execDetached(["systemctl", "reboot"]) }
    function poweroff() { Quickshell.execDetached(["systemctl", "poweroff"]) }

    // ── Signal, in bands of WifiIcon.qml (0-3) and CellIcon.qml (0-4) ───
    function wifiBars() {
        return !wifi ? 0 : wifi.dbm >= -60 ? 3 : wifi.dbm >= -70 ? 2 : 1
    }
    readonly property bool cellOn: !!cell && cell.state !== "disabled" && cell.state !== "failed"
    function cellBars() {
        const q = cell ? cell.quality : 0
        return q >= 70 ? 4 : q >= 45 ? 3 : q >= 25 ? 2 : q > 0 ? 1 : 0
    }

    // ── Icon names (Material Symbols) ───────────────────────────────────
    function wifiIcon() {
        if (!wifiPowered) return "signal_wifi_off"
        if (!wifi) return "signal_wifi_0_bar"
        const dbm = wifi.dbm
        if (dbm >= -55) return "signal_wifi_4_bar"
        if (dbm >= -67) return "network_wifi_3_bar"
        if (dbm >= -75) return "network_wifi_2_bar"
        return "network_wifi_1_bar"
    }
    function cellIcon() {
        const c = cell
        if (!c || c.state === "disabled" || c.state === "failed")
            return "signal_cellular_off"
        const q = c.quality
        if (q >= 70) return "signal_cellular_4_bar"
        if (q >= 45) return "signal_cellular_3_bar"
        if (q >= 25) return "signal_cellular_2_bar"
        if (q > 0)   return "signal_cellular_1_bar"
        return "signal_cellular_0_bar"
    }
}

