pragma Singleton

// The song of the music app (Lemon), for the island: its MPRIS player, and
// whether the island should show it. What MPRIS cannot say (saved or not, the
// words, what follows) comes from the file its service writes, which also
// keeps the last song when nothing plays: the home screen's widget shows it.
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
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
    readonly property bool shown: player !== null && title !== "" && (playing || recent || held)
    onPlayingChanged: if (playing) { recent = true; pauseTimer.stop() } else pauseTimer.restart()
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
    // orders: heart, lyrics, play, pause, next, previous; starts it if needed
    readonly property string app: Quickshell.env("HOME") + "/.local/bin/lemon"
    function order(what) { Quickshell.execDetached([app, "--do", what]) }
    function toggle() { player ? player.togglePlaying() : order("play") }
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
