import QtQuick
import Quickshell
import qs.modules.music.system

// Tells Discord which song plays, a moment after a change, so skipping through songs is one message and not ten.
Scope {
    id: root
    readonly property var p: Playback.player
    readonly property string song: (root.p?.trackTitle ?? "") + "\n" + (root.p?.trackArtist ?? "") + "\n" + (root.p?.trackArtUrl ?? "") + "\n" + Playback.isPlaying + "\n" + Discord.clientId
    onSongChanged: if (Discord.clientId.length > 0) soon.restart()
    Connections { target: SoloistPlayer; function onUiSeekAtChanged() { if (Discord.clientId.length > 0) soon.restart() } }
    Timer {
        id: soon
        interval: 600
        onTriggered: {
            const art = String(root.p?.trackArtUrl ?? "").replace(/^spotify:image:/, "https://i.scdn.co/image/")
            Discord.update(root.p?.trackTitle ?? "", root.p?.trackArtist ?? "", art, Playback.isPlaying, Playback.now(), Number(root.p?.length ?? 0))
        }
    }
}
