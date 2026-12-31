import QtQuick
import qs.modules.music

// A short list of songs inside a page (Home, search, stats). Playing one goes on with the songs under it.
Column {
    id: root
    property var songs: []
    property bool heads: true
    property bool numbers: false
    property bool plays: false                 // each song brings its own `plays`
    property alias cols: columns
    property int sel: -1
    onSongsChanged: sel = -1
    SongColumns { id: columns; width: root.width; art: true; numbers: root.numbers; plays: root.plays }
    SongHeader { visible: root.heads; width: root.width; cols: columns }
    // keys from the window (see CollectionPage)
    function key(k: string): bool {
        if (k === "down" || k === "up") { root.sel = Math.max(0, Math.min(root.songs.length - 1, root.sel + (k === "down" ? 1 : -1))); return root.songs.length > 0 }
        const t = root.songs[root.sel]
        if (!t) return false
        if (k === "play") root.play(root.sel)
        else if (k === "queue") { MusicStore.know([t]); MusicApi.queue(t.uri); MusicStore.tell("Added to the queue") }
        else if (k === "add") MusicStore.pickTrack = t
        else if (k === "clear") root.sel = -1
        else return false
        return true
    }
    function play(i: int): void { const t = root.songs[i]; Playback.optimistic(t.name ?? "", MusicStore.artistsOf(t), MusicStore.artOf(t, true)); MusicApi.playUris(root.songs.map(x => x.uri), i) }
    Repeater {
        model: root.songs
        delegate: SongRow {
            required property var modelData
            required property int index
            width: root.width; track: modelData; cols: columns; number: root.numbers ? index + 1 : 0; selected: root.sel === index
            onPlay: MusicApi.playUris(root.songs.map(x => x.uri), index)
            onPick: root.sel = index
            onAsked: p => { root.sel = index; MusicStore.songMenu(track, p.x, p.y, { play: () => root.play(index) }) }
        }
    }
}
