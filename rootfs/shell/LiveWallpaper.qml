// The wallpaper's animation (Fondos makes it), over its still picture: no
// sound, over and over, paused while `playing` is false. Wallpaper.qml
// loads it only when there is one, so QtMultimedia and its decoder take no
// memory otherwise.
import QtQuick
import QtMultimedia

VideoOutput {
    id: out
    property url file
    property bool playing: true
    fillMode: VideoOutput.PreserveAspectCrop
    // in once there is a picture: no black before the first one
    property bool seen: false       // stays: each turn starts from 0 again
    opacity: seen ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: 250 } }
    MediaPlayer {
        id: player
        source: out.file
        videoOutput: out
        loops: MediaPlayer.Infinite
        onPositionChanged: if (player.position > 0) out.seen = true
        onSourceChanged: if (out.playing) play()
        onErrorOccurred: (e, text) => console.warn("wallpaper animation:", text)
    }
    onPlayingChanged: playing ? player.play() : player.pause()
    Component.onCompleted: if (playing) player.play()
}
