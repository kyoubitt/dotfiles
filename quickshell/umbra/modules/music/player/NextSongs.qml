pragma Singleton

import QtQuick
import Quickshell
import qs.modules.music

// What plays after this song. Orbit's own player knows it; with the Spotify app, Spotify is asked while somebody looks.
Singleton {
    id: root
    readonly property bool here: EchoPlayer.engine === "soloist"
    property int watchers: 0
    property var asked: []
    readonly property var songs: root.here ? SoloistPlayer.nextTracks : root.asked
    readonly property int mine: !root.here ? 0 : SoloistPlayer.nextUserCount          // the first `mine` are your queue, the rest the list
    readonly property bool own: root.here && SoloistPlayer.ownFeed                    // Orbit feeds the list itself, so songs can be taken out
    function ask(): void { MusicApi.playerQueue(q => { root.asked = (q?.queue ?? []).filter(t => t?.uri) }) }
    function look(): void { if (!root.here) root.ask(); else SoloistPlayer.send({ command: "get_queue", limit: 20 }) }
    onWatchersChanged: if (watchers > 0) root.look()
    Connections { target: MusicStore; enabled: root.watchers > 0 && !root.here; function onTrackKeyChanged() { root.ask() } }
    // a song just queued shows up a moment later
    Connections { target: MusicStore; enabled: root.watchers > 0 && !root.here; function onNoteChanged() { if (MusicStore.note.startsWith("Added")) soon.restart() } }
    Timer { id: soon; interval: 900; onTriggered: root.ask() }
    function play(i: int): void {
        const t = root.songs[i]; if (!t) return
        Playback.optimistic(t.name ?? "", MusicStore.artistsOf(t), MusicStore.artOf(t, true))
        if (root.here) SoloistPlayer.playFromNext(i); else MusicApi.playUris(root.asked.map(x => x.uri), i)
    }
}
