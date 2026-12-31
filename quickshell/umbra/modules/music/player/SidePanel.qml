import QtQuick
import qs.modules.music

// The panel on the right: what plays next, the words, or the song itself.
Rectangle {
    id: root
    property bool over: false                   // over the page (half a screen): solid, so nothing shows through
    property bool roomy: false                  // a wide window: the lyrics take the room the sidebar gives up
    readonly property bool wideWords: roomy && MusicStore.panel === "lyrics"
    width: MusicStore.panel !== "lyrics" ? 400 : wideWords ? 660 : 480
    color: over ? OrbitStyle.popup : OrbitStyle.side
    MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onWheel: w => w.accepted = true }
    MouseArea { width: parent.width; height: OrbitStyle.bar
        onPressed: root.Window.window?.startSystemMove()
        onDoubleClicked: { const w = root.Window.window; if (w) w.maximized = !w.maximized } }
    IconButton { x: 12; y: 10; icon: "panel_close"; tip: "Close this panel"; onTapped: MusicStore.panel = "" }
    Tabs { x: 58; y: 12; model: [{ v: "queue", l: "Queue" }, { v: "lyrics", l: "Lyrics" }, { v: "song", l: "Song" }]; value: MusicStore.panel; onPicked: v => MusicStore.panel = v }
    IconButton { visible: MusicStore.panel === "lyrics"; x: 304; y: 10; icon: "open_in_full"; size: 20; tip: "Lyrics in full screen"; onTapped: MusicStore.immersive = true }
    Component { id: cQueue; QueueList {} }
    Component { id: cLyrics; Item {
        LyricsView { id: words; anchors.fill: parent; size: Math.round(MusicStore.lyricsPx * (root.wideWords ? 1.3 : 1)); position: clock.pos } } }
    Component { id: cSong; SongInfo {} }
    // the song's clock, read each frame, only while the words are on show and it plays
    FrameAnimation { id: clock; property real pos: Math.max(0, Playback.now() - Playback.latency)
        running: root.visible && MusicStore.panel === "lyrics" && Playback.isPlaying && MusicStore.active && !MusicStore.immersive
        onTriggered: pos = Math.max(0, Playback.now() - Playback.latency) }
    Loader { y: OrbitStyle.bar + 4; width: parent.width; height: parent.height - y; active: root.visible
        sourceComponent: MusicStore.panel === "lyrics" ? cLyrics : MusicStore.panel === "song" ? cSong : cQueue }
}
