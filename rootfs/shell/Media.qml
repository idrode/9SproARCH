pragma Singleton

// The song of the music app (Lemon), for the island: its MPRIS player, and
// whether the island should show it. Lemon keeps the bus name of the app it
// comes from, Sonora.
import Quickshell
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

    function clock(s) {
        s = Math.max(0, Math.floor(s))
        return Math.floor(s / 60) + ":" + String(s % 60).padStart(2, "0")
    }
}
