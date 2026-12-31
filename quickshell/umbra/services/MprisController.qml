pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import qs
import qs.modules.common

// The media players on the bus, and the one that counts: whichever last started, stopped or was picked by hand.
Singleton {
    id: root

    // Some are only another's echo: playerctld repeats them all, and Plasma's browser helper speaks for the browsers.
    readonly property var players: {
        const all = [...Mpris.players.values], name = p => p.dbusName.replace("org.mpris.MediaPlayer2.", "")
        if (!(Config.options?.media?.filterDuplicatePlayers ?? true)) return all
        const helper = all.some(p => name(p).startsWith("plasma-browser-integration"))
        return all.filter(p => !name(p).startsWith("playerctld") && !/.\.mpd$/.test(name(p)) && !(helper && /^(firefox|chromium)/.test(name(p))))
    }
    property MprisPlayer picked: null
    readonly property MprisPlayer activePlayer: players.includes(picked) ? picked : players.find(p => p.isPlaying) ?? players[0] ?? null
    function setActivePlayer(player: MprisPlayer): void { picked = player }
    Instantiator {
        model: ScriptModel { values: root.players }
        Connections {
            required property MprisPlayer modelData
            target: modelData
            function onPlaybackStateChanged(): void { root.picked = target }
            Component.onCompleted: if (modelData.isPlaying) root.picked = modelData
        }
    }

    readonly property bool isPlaying: activePlayer?.isPlaying ?? false
    readonly property bool canGoNext: activePlayer?.canGoNext ?? false
    readonly property bool canGoPrevious: activePlayer?.canGoPrevious ?? false
    function togglePlaying(): void { if (activePlayer?.canTogglePlaying) activePlayer.togglePlaying() }
    function next(): void { if (canGoNext) activePlayer.next() }
    function previous(): void { if (canGoPrevious) activePlayer.previous() }

    // The song as one piece: title, artist and cover come one by one, and nobody should see half of the next song.
    property var activeTrack: song()
    function song(): var {
        const p = activePlayer
        return { uniqueId: p?.uniqueId ?? 0, artUrl: p?.trackArtUrl ?? "", title: p?.trackTitle || "Unknown Title", artist: p?.trackArtist || "Unknown Artist", album: p?.trackAlbum || "Unknown Album" }
    }
    onActivePlayerChanged: activeTrack = song()
    Connections {
        target: root.activePlayer
        function onPostTrackChanged(): void { root.activeTrack = root.song() }
        // a cover may come late, or early and then belongs to the next song
        function onTrackArtUrlChanged(): void { if (target.uniqueId === root.activeTrack.uniqueId) root.activeTrack = root.song() }
    }

    // a media key: does it, and shows it
    function key(what: string, act: var): void { GlobalStates.osdMediaAction = what; act(); GlobalStates.osdMediaOpen = true }
    IpcHandler {
        target: "mpris"
        function pauseAll(): void { for (const p of Mpris.players.values) if (p.canPause) p.pause() }
        function playPause(): void { root.key(root.isPlaying ? "pause" : "play", root.togglePlaying) }
        function previous(): void { root.key("previous", root.previous) }
        function next(): void { root.key("next", root.next) }
    }
}
