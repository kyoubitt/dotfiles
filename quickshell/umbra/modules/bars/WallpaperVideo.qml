import QtQuick
import QtMultimedia

// A video wallpaper: silent, without end. Shown from its first frame on; the still picture is underneath (WallpaperStage).
Item {
    id: root
    property alias source: player.source
    property bool on: false
    property bool paused: false
    property bool ready: false
    signal gone()
    readonly property bool runs: on && !paused
    onRunsChanged: turn()
    onSourceChanged: { ready = false; turn() }
    function turn(): void { if (String(player.source) === "") return; if (runs) player.play(); else player.pause() }

    opacity: on && ready ? 1 : 0
    visible: opacity > 0
    Behavior on opacity { NumberAnimation { duration: 300 } }
    onOpacityChanged: if (opacity === 0 && !on) gone()

    MediaPlayer {
        id: player
        videoOutput: out                   // no audio output: the sound is not even decoded
        loops: MediaPlayer.Infinite
        onPositionChanged: if (position > 0) root.ready = true
        onErrorOccurred: (error, text) => console.warn("[WallpaperVideo]", text)
    }
    VideoOutput { id: out; anchors.fill: parent; fillMode: VideoOutput.PreserveAspectCrop }
}
