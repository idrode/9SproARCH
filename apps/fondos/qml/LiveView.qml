// A wallpaper's animation, over its still picture: no sound, over and over.
// In a Loader: without QtMultimedia only the still picture shows.
import QtQuick
import QtMultimedia

VideoOutput {
    id: out
    property url file
    property bool playing: true
    fillMode: VideoOutput.PreserveAspectCrop
    MediaPlayer {
        id: player
        source: out.file
        videoOutput: out
        loops: MediaPlayer.Infinite
    }
    onPlayingChanged: playing ? player.play() : player.pause()
    Component.onCompleted: if (playing) player.play()
}
