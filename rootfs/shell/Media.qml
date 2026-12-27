pragma Singleton

// The song of the music app (Lemon), for the island: its MPRIS player, and
// whether the island should show it. What MPRIS cannot say (saved or not, the
// words, what follows) comes from the file its service writes, which also
// keeps the last song when nothing plays: the home screen's widget shows it.
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import Quickshell.Wayland
import QtQuick

Singleton {
    id: root

    readonly property var player: Mpris.players.values.find(p =>
        p.desktopEntry === "lemon" || p.identity === "Lemon") ?? null
    readonly property bool playing: player !== null && player.isPlaying
    readonly property string title:  player ? (player.trackTitle || "") : ""
    readonly property string artist: player ? (player.trackArtist || "") : ""
    readonly property string art:    player ? (player.trackArtUrl || "") : ""

    // Shown while it plays and a minute after a pause, to go on from there;
    // not for a song only left loaded. The island's player open holds it.
    property bool held: false
    property bool recent: false
    readonly property bool shown: player !== null && title !== "" && !dismissed && (playing || recent || held)
    // Its window closed: off the island a second later. Back with the window, or on playing again
    // after a real pause (not the gap between two songs)
    readonly property bool windowOpen: ToplevelManager.toplevels.values.some(t => (t.appId || "").toLowerCase() === "lemon")
    property bool dismissed: false
    onWindowOpenChanged: if (windowOpen) { dismissed = false; closedTimer.stop() } else closedTimer.restart()
    // closing it also ends its service (user request: music only with the app
    // open or minimised). It saves the queue and the place as it leaves
    Timer {
        id: closedTimer; interval: 1000
        onTriggered: { root.dismissed = true; Quickshell.execDetached(["pkill", "-TERM", "-f", "lemon --daemon$"]) }
    }
    Timer { id: songGap; interval: 3000 }
    onPlayingChanged: {
        if (!playing) { pauseTimer.restart(); songGap.restart(); return }
        if (!songGap.running) dismissed = false
        recent = true; pauseTimer.stop()
    }
    onPlayerChanged: if (!player) recent = false
    Timer { id: pauseTimer; interval: 60000; onTriggered: root.recent = false }

    property var now: ({})
    readonly property bool saved: now.saved === true
    readonly property string next: now.next ? now.next.name : ""
    // the last song, also with the player gone
    readonly property string lastTitle: title || (now.song ? now.song.name : "")
    readonly property string lastArtist: title ? artist : (now.song ? now.song.artists : "")
    readonly property string lastArt: art || (now.art ? "file://" + now.art : "")
    FileView {
        path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/lemon-now.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: { try { root.now = JSON.parse(text()) || {} } catch (e) { root.now = {} } }
    }
    // orders: heart, lyrics, play, pause, next, previous. With Lemon closed the
    // widget's buttons open it instead: nothing plays without its window
    readonly property string app: Quickshell.env("HOME") + "/.local/bin/lemon"
    function order(what) { if (windowOpen) Quickshell.execDetached([app, "--do", what]); else open() }
    function toggle() { player && windowOpen ? player.togglePlaying() : order("play") }
    function open() { Status.joinWindows(); Quickshell.execDetached([app]) }
    // the line sung at t (ms), "" without timed words
    function line(t) {
        const w = now.lyrics
        if (!w || !w.synced || !now.song || w.id !== now.song.id) return ""
        let s = ""
        for (const l of w.lines) { if (l.t > t + 250) break; s = l.text }
        return s
    }

    function clock(s) {
        s = Math.max(0, Math.floor(s))
        return Math.floor(s / 60) + ":" + String(s % 60).padStart(2, "0")
    }
}
