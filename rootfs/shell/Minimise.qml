// Minimising, as on Android: the app's picture comes along with the finger
// from the bottom edge and, let go, flies into its icon (dock, else home
// screen), taking the finger's speed with it. Driven by Gestures.qml:
//
//   prepare()      a finger on the edge: a picture of the window is taken
//   begin()        the swipe starts
//   follow(up,dx)  px moved: the picture shrinks and goes with the finger
//   fly(vx,vy)     let go: to the icon, and the desktop goes home meanwhile
//   toOverview()   let go for the overview: shrinks along with it
//   open()         the way back: an app already open grows out of its icon
//   cancel()       back to its place;  drop(): gone at once
//
// Under the picture goes the wallpaper, over the real window, so there is
// only one of them to be seen; as it fades the home screen comes in.
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import QtQuick

Item {
    id: mini
    required property var gestures      // Gestures.qml: iconOf(), goHome()

    // "" nothing | take: waiting for the picture | follow | fly | landed | back | overview | drop
    // and to open: ask (waiting for the picture) | rise | risen
    property string phase: ""
    property bool flyWhenReady: false
    property bool armed: false          // a picture asked for, the swipe not begun
    property bool pictured: false       // and it is there
    property rect from                  // the window
    property rect to                    // its icon
    property string icon: ""
    property var ids: []                // the icon's app, hidden there while it is on its way
    property bool toHome: false         // on the home screen, not in the dock
    property real up: 0
    property real dx: 0
    property real dropDx: 0             // dx when the swipe turned sideways
    property real time: 0               // s in this phase
    property real homeAt: -1            // when, in the flight, the window was gone

    // the picture on the screen (its centre), and its speeds, px/s
    property real cx: 0
    property real cy: 0
    property real w: 1
    property real h: 1
    property real vx: 0
    property real vy: 0
    property real vw: 0
    property real vh: 0
    property real cover: 0
    property real shade: 1              // opacity of all of it
    readonly property bool on: phase !== "" && phase !== "take" && phase !== "ask"
    // 0 the window .. 1 the icon's size
    readonly property real near: phase !== "fly" && phase !== "landed" && phase !== "rise" ? 0
        : Math.max(0, Math.min(1, (from.width - w) / Math.max(1, from.width - to.width)))
    // its corners: a fullscreen window has none, they grow as it lifts off
    readonly property real corner: from.x > 0 ? 30 : 30 * ramp(from.width - w, 0, from.width * 0.06)
    function ramp(v, a, b) { const t = Math.max(0, Math.min(1, (v - a) / (b - a))); return t * t * (3 - 2 * t) }

    anchors.fill: parent
    visible: phase !== ""

    Binding { target: DockApps; property: "arriving"; value: mini.phase === "fly" || mini.phase === "rise" ? mini.ids : [] }
    Binding { target: DockApps; property: "arrivingHome"; value: mini.toHome }

    // the finger is down: the picture takes a few frames, and a quick swipe is
    // over before that. Nothing shows until begin().
    function prepare() {
        const t = ToplevelManager.activeToplevel
        if (!t || phase !== "") return
        settle()
        Hyprland.refreshToplevels()
        armed = true; pictured = false
        phase = "take"
        view.captureSource = t
    }
    function unprepare() { if (armed) end() }
    function begin() {
        if (opening) { settle(); drain() }
        const t = ToplevelManager.activeToplevel
        if (!t) return false
        const early = armed && view.captureSource === t
        armed = false
        flyWhenReady = false
        up = 0; dx = 0
        vx = vy = vw = vh = 0
        if (early) { if (pictured) ready(); return true }
        view.captureSource = null
        phase = "take"
        reveal()
        view.captureSource = t
        return true
    }
    function ready() {
        if (armed) { pictured = true; return }
        const o = Hyprland.activeToplevel ? Hyprland.activeToplevel.lastIpcObject : null
        from = o && o.at && o.size ? Qt.rect(o.at[0], o.at[1], o.size[0], o.size[1])
             : Qt.rect(0, Theme.barHeight, width, height - Theme.barHeight - Theme.navHeight)
        cx = from.x + from.width / 2; cy = from.y + from.height / 2
        w = from.width; h = from.height
        shade = 1; cover = 1
        time = 0
        phase = "follow"
        if (flyWhenReady) { flyWhenReady = false; launch(true) }
    }
    // the home screen comes in: from a little further away, with the dock
    function reveal() { if (DockApps.reveal < 1 && !revealAnim.running) revealAnim.restart() }
    NumberAnimation { id: revealAnim; target: DockApps; property: "reveal"; from: 0; to: 1; duration: 280; easing.type: Easing.OutCubic }
    function follow(u, x) { up = Math.max(0, u); dx = x }
    function fly(fingerX, fingerY) {
        const cap = v => Math.max(-2600, Math.min(2600, v))
        if (phase === "follow") {      // it goes on at the speed it already has
            vx = cap(vx); vy = cap(vy)
            launch(false)
        } else {
            if (phase !== "take" && !begin()) { gestures.goHome(); return }
            vx = cap(fingerX * 0.5); vy = cap(fingerY * 0.8)
            flyWhenReady = true
            noPicture.restart()
        }
    }
    // no picture in time: home all the same
    Timer { id: noPicture; interval: 250; onTriggered: if (mini.phase === "take") { mini.end(); mini.gestures.goHome() } }
    function launch(fresh) {
        noPicture.stop()
        const t = view.captureSource, spot = gestures.iconOf(t ? t.appId || "" : "")
        icon = spot ? spot.icon : ""
        ids = spot ? spot.ids : []
        toHome = !!spot && spot.home
        to = spot ? Qt.rect(spot.x - spot.s / 2, spot.y - spot.s / 2, spot.s, spot.s)
                  : Qt.rect(width / 2 - from.width * 0.09, height - from.height * 0.18, from.width * 0.18, from.height * 0.18)
        time = 0
        homeAt = -1
        revealAnim.stop()
        DockApps.reveal = 0
        phase = "fly"
        // just drawn: the desktop changes once the picture is on the screen
        if (fresh) goSoon.restart(); else gestures.goHome()
    }
    Timer { id: goSoon; interval: 34; onTriggered: mini.gestures.goHome() }
    function toOverview() { if (phase === "follow") { time = 0; phase = "overview" } else end() }
    function cancel()     { if (phase === "follow") { time = 0; phase = "back" } else if (!flyWhenReady && phase === "take") end() }
    function drop()       { if (phase === "follow") { time = 0; dropDx = dx; phase = "drop" } else if (phase === "take") end() }
    function end() { reveal(); armed = false; phase = ""; flyWhenReady = false; view.captureSource = null }

    // ── Open ────────────────────────────────────────────────────────────
    property var opening: null          // Hyprland's toplevel
    property var before: null           // the one its workspace was left at
    readonly property bool rising: phase === "ask" || phase === "rise"
    property real calm: 0               // s with the window in place
    Component.onCompleted: DockApps.riser = mini
    function open(t, spot, entry) {
        const now = Hyprland.activeToplevel
        if (phase !== "") { settle(); drain() }
        opening = t
        // it is the one shown, or there is nowhere to come from
        if (!t.wayland) { bring(); opening = null; return }
        if (t.workspace === Hyprland.focusedWorkspace) {     // beside the one shown: over to it
            if (now !== t) Hyprland.dispatch('hl.dsp.focus({ window = "address:0x' + t.address.replace(/^0x/, "") + '" })')
            opening = null
            return
        }
        Hyprland.refreshToplevels()
        const age = w => w.lastIpcObject && w.lastIpcObject.focusHistoryID !== undefined ? w.lastIpcObject.focusHistoryID : 999
        before = t.workspace ? t.workspace.toplevels.values.slice().sort((a, b) => age(a) - age(b))[0] || null : null
        icon = entry.icon
        const s = spot ? spot.s : width * 0.18
        to = spot ? Qt.rect(spot.x - s / 2, spot.y - s / 2, s, s) : Qt.rect((width - s) / 2, height - s * 2, s, s)
        ids = spot && (spot.home || spot.dock) ? [entry.id] : []
        toHome = !!spot && !!spot.home
        phase = "ask"
        view.captureSource = null
        Status.askHyprland("appnow ready 0x" + t.address.replace(/^0x/, ""))
        pose.restart()
        noShot.restart()
    }
    function bring() { if (opening) Status.askHyprland("appnow 0x" + opening.address.replace(/^0x/, "")) }
    // once it is in the middle, out of sight (PhoneTouch.cpp)
    Timer { id: pose; interval: 24; onTriggered: if (mini.phase === "ask" && mini.opening) view.captureSource = mini.opening.wayland }
    // no picture in time: there all the same
    Timer { id: noShot; interval: 250; onTriggered: if (mini.phase === "ask") { mini.bring(); mini.drain() } }
    function rise() {
        noShot.stop()
        const o = opening.lastIpcObject
        const fw = o && o.size ? o.size[0] : width - 30
        const fh = o && o.size ? o.size[1] : height - Theme.barHeight - Theme.navHeight
        // on the tape it comes to the middle
        from = Qt.rect(o && o.floating ? o.at[0] : (width - fw) / 2, o && o.at ? o.at[1] : Theme.barHeight, fw, fh)
        cx = to.x + to.width / 2; cy = to.y + to.height / 2
        w = to.width; h = to.height
        vx = vy = vw = vh = 0
        shade = 1; cover = 0; calm = 0
        time = 0
        revealAnim.stop()
        goAway.restart()
        phase = "rise"
    }
    NumberAnimation { id: goAway; target: DockApps; property: "reveal"; from: 1; to: 0; duration: 200; easing.type: Easing.OutCubic }
    // the home screen is whole again, once the app hides it
    Timer { id: whole; interval: 260; onTriggered: DockApps.reveal = 1 }
    function settle() { goAway.stop(); whole.stop(); if (opening || DockApps.reveal < 1 && !revealAnim.running) DockApps.reveal = 1 }
    function drain() { noShot.stop(); pose.stop(); armed = false; flyWhenReady = false; phase = ""; opening = null; view.captureSource = null }
    // home was asked for on the way
    function giveUp() { if (rising) unpose(); if (rising || phase === "risen") { settle(); drain() } }
    function unpose() { if (before && before !== opening) Status.askHyprland("appnow ready 0x" + before.address.replace(/^0x/, "")) }
    // a swipe up on the way: back into the icon, from where it is
    function turnBack() {
        if (phase !== "rise") { giveUp(); return }
        unpose()
        goAway.stop()
        opening = null
        time = 0; homeAt = -1
        phase = "fly"
    }

    // one step of a spring: k from its speed (1/s), z 1 without bounce
    function pull(p, v, goal, f, z, dt) {
        const n = Math.max(1, Math.ceil(dt / 0.004)), s = dt / n
        for (let i = 0; i < n; i++) { v += (f * f * (goal - p) - 2 * z * f * v) * s; p += v * s }
        return [p, v]
    }
    function toward(x, y, tw, th, fPos, zPos, fW, fH, dt) {
        let r = pull(cx, vx, x, fPos, zPos, dt); cx = r[0]; vx = r[1]
        r = pull(cy, vy, y, fPos, zPos, dt);     cy = r[0]; vy = r[1]
        r = pull(w, vw, tw, fW, 1, dt);          w = Math.max(1, r[0]); vw = r[1]
        r = pull(h, vh, th, fH, 1, dt);          h = Math.max(1, r[0]); vh = r[1]
        return Math.abs(cx - x) < 0.6 && Math.abs(cy - y) < 0.6 && Math.abs(w - tw) < 0.6 && Math.abs(h - th) < 0.6
               && Math.abs(vx) + Math.abs(vy) < 30
    }

    FrameAnimation {
        running: mini.on
        onTriggered: {
            const dt = Math.min(0.034, frameTime), f = mini.from
            const fx = f.x + f.width / 2, fy = f.y + f.height / 2
            mini.time += dt
            const t = mini.time
            switch (mini.phase) {
            case "follow": {
                const s = 1 - 0.55 * (1 - Math.exp(-mini.up / (mini.height * 0.6)))
                // its lower edge goes with the finger; a little behind, which
                // also hides that the picture came a frame or two late; low
                // down, a finger going sideways may be off to another app
                const x = fx + mini.dx * 0.6 * mini.ramp(mini.up, 15, 70), y = f.y + f.height - mini.up * 0.9 - f.height * s / 2
                const k = 1 - Math.exp(-dt * 60), d = Math.max(0.004, dt)
                const mx = (x - mini.cx) * k, my = (y - mini.cy) * k
                const mw = (f.width * s - mini.w) * k, mh = (f.height * s - mini.h) * k
                mini.cx += mx; mini.cy += my; mini.w += mw; mini.h += mh
                // its own speeds, for the flight to take over without a jolt
                mini.vx += (mx / d - mini.vx) * 0.4; mini.vy += (my / d - mini.vy) * 0.4
                mini.vw += (mw / d - mini.vw) * 0.4; mini.vh += (mh / d - mini.vh) * 0.4
                break
            }
            case "fly": {
                const o = mini.to
                const there = mini.toward(o.x + o.width / 2, o.y + o.height / 2, o.width, o.height, 18, 0.92, 18, 21, dt)
                // the wallpaper goes once the window under it is gone
                if (mini.homeAt < 0 && (t > 0.12 || !Status.hasWindows(Hyprland.focusedWorkspace))) { mini.homeAt = t; mini.reveal() }
                mini.cover = mini.homeAt < 0 ? 1 : 1 - mini.ramp(t, mini.homeAt + 0.01, mini.homeAt + 0.09)
                if (mini.icon === "") mini.shade = 1 - mini.ramp(mini.near, 0.55, 0.97)
                if (there || t > 0.6) { mini.time = 0; mini.phase = "landed" }
                break
            }
            case "rise": {
                // a soft start, or the first frames, late, skip the icon
                const k = 0.4 + 0.6 * mini.ramp(t, 0, 0.13), d = t < 0.035 ? Math.min(dt, 0.009) : dt
                mini.toward(fx, fy, f.width, f.height, 22 * k, 1, 24 * k, 21 * k, d)
                // as good as there: the window under it, and out
                if ((f.width - mini.w < 6 && f.height - mini.h < 12) || t > 0.6) { mini.time = 0; mini.bring(); mini.phase = "risen" }
                break
            }
            case "risen": {
                mini.toward(fx, fy, f.width, f.height, 26, 1, 26, 26, dt)
                const now = Hyprland.activeToplevel
                if (now === mini.opening || t > 0.4) mini.calm += dt
                mini.shade = 1 - mini.ramp(mini.calm, 0.05, 0.14)
                if (mini.calm > 0.14) { goAway.stop(); DockApps.reveal = 0; whole.restart(); mini.drain() }
                break
            }
            case "landed":      // the real icon is back under it before it goes
                if (t > 0.05) mini.end()
                break
            case "back":
                if (mini.toward(fx, fy, f.width, f.height, 20, 1, 20, 20, dt) || t > 0.6) mini.end()
                break
            case "overview": {  // where the overview takes the window, and over to it
                const s = mini.gestures.overviewScale
                mini.toward(mini.width / 2 + (fx - mini.width / 2) * s, mini.height / 2 + (fy - mini.height / 2) * s,
                            f.width * s, f.height * s, 15.4, 0.79, 15.4, 15.4, dt)
                // first the wallpaper goes, behind the picture; then the picture,
                // once the window under it is where it is
                mini.cover = 1 - mini.ramp(t, 0.1, 0.24)
                mini.shade = 1 - mini.ramp(t, 0.24, 0.34)
                if (t > 0.34) mini.end()
                break
            }
            case "drop":
                // back over its window, which already goes with the finger
                // (PhoneTouch.cpp, TAPE_GAIN), and out. With no app on that
                // side the window stays, and so does its picture.
                const went = mini.dx - mini.dropDx
                mini.toward(fx + (mini.gestures.appBeside(went) ? went * 1.5 : 0), fy, f.width, f.height, 45, 1, 45, 45, dt)
                mini.cover = 1 - mini.ramp(t, 0, 0.08)
                mini.shade = 1 - mini.ramp(t, 0.06, 0.16)
                if (t > 0.16) mini.end()
                break
            }
        }
    }

    // the wallpaper, only where the window is
    Item {
        x: mini.from.x - 4; y: mini.from.y - 4
        width: mini.from.width + 8; height: mini.from.height + 8
        clip: true
        visible: mini.on && opacity > 0
        opacity: mini.cover * (mini.phase === "drop" ? mini.shade : 1)
        // not under a picture that is there: both fading, it would darken
        Rectangle { anchors.fill: parent; color: "#000000"; visible: paper.status !== Image.Ready && !Theme.neo }
        Item {
            x: -parent.x; y: -parent.y
            width: mini.width; height: mini.height
            NeoPattern { anchors.fill: parent; visible: Theme.neo && Status.wallpaper === "" }
            Image {
                id: paper
                anchors.fill: parent
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                cache: false
                sourceSize: Qt.size(Math.round(mini.width * 2), Math.round(mini.height * 2))
                source: Status.wallpaper === "" || mini.width <= 0 ? "" : "file://" + Status.wallDir + "/" + Status.wallpaper
            }
        }
    }

    ScreencopyView {
        id: view
        width: mini.from.width > 0 ? mini.from.width : 528
        height: sourceSize.width > 0 ? width * sourceSize.height / sourceSize.width : width * 2
        live: false
        visible: false
        onHasContentChanged: if (hasContent) { if (mini.phase === "take") mini.ready(); else if (mini.phase === "ask") mini.rise() }
    }
    ShaderEffectSource { id: shot; sourceItem: view; mipmap: true; smooth: true; visible: false; width: 1; height: 1 }
    // the picture, cut to the shape it has on the way (scripts/minimise.frag;
    // compiled with qsb --glsl "100 es,120,150" --hlsl 50 --msl 12)
    ShaderEffect {
        x: mini.cx - width / 2; y: mini.cy - height / 2
        width: mini.w; height: mini.h
        visible: mini.on && opacity > 0
        opacity: mini.shade * (mini.icon !== "" ? 1 - mini.ramp(mini.near, 0.93, 0.99) : 1)
        property var source: shot
        property size size: Qt.size(width, height)
        property real radius: Theme.r(Math.min(width / 2, mini.corner + (Math.min(width, height) * 0.2237 - mini.corner) * mini.near))
        property real aspect: view.height / Math.max(1, view.width)
        fragmentShader: Qt.resolvedUrl("scripts/minimise.frag.qsb")
    }
    AppIcon {
        implicitWidth: Math.max(1, mini.to.width)
        icon: mini.icon
        x: mini.cx - width / 2; y: mini.cy - height / 2
        scale: mini.w / Math.max(1, width)
        visible: mini.on && mini.icon !== "" && opacity > 0
        opacity: mini.ramp(mini.near, 0.82, 0.95)     // only when it is nearly there
    }
}
