import QtQuick
import qs.modules.music

// Home: what you listened to last, then your playlists, albums and artists, all as covers.
Page {
    id: root
    property string show: "recent"
    property var songs: []
    // the songs you played, each one once
    Component.onCompleted: MusicApi.recent(t => { if (!root) return; const seen = {}; root.songs = (t ?? []).map(x => x?.track ?? x).filter(x => x?.uri && !seen[x.uri] && (seen[x.uri] = true)).slice(0, 12) })
    function key(k: string): bool { return show === "recent" && list.key(k) }
    readonly property var kindList: show === "playlist" ? MusicStore.lists.filter(l => l && !MusicStore.isHidden(l.id)) : show === "album" ? MusicStore.savedAlbums : show === "artist" ? MusicStore.followedArtists : []
    Tabs { x: -14; model: [{ v: "recent", l: "Recent" }, { v: "playlist", l: "Playlists" }, { v: "album", l: "Albums" }, { v: "artist", l: "Artists" }]; value: root.show; onPicked: v => root.show = v }

    TileGrid { visible: root.show === "recent" && MusicStore.quickTiles.length > 0; width: parent.width; title: "Pick up where you left off"; model: MusicStore.quickTiles; kind: "mixed"; line: true }
    TileGrid { visible: root.show === "recent" && MusicStore.topArtistsList.length > 0; width: parent.width; title: "Artists you play most"; model: MusicStore.topArtistsList; kind: "artist"; big: true; rows: columns >= 6 ? 1 : 2 }
    TileGrid { visible: root.show === "recent" && MusicStore.topAlbums.length > 0; width: parent.width; title: "Albums you play most"; model: MusicStore.topAlbums; kind: "album"; big: true; rows: columns >= 6 ? 1 : 2 }

    Column {
        visible: root.show === "recent" && root.songs.length > 0; width: parent.width
        Label { height: 40; size: 20; text: "Songs you played" }
        SongList { id: list; x: -32; width: parent.width + 64; songs: root.songs; heads: false }
    }

    TileGrid { visible: root.kindList.length > 0; width: parent.width; big: true; kind: root.show === "recent" ? "playlist" : root.show; model: root.kindList }
    Label { height: 24; color: OrbitStyle.sub
        visible: root.show === "recent" ? MusicStore.quickTiles.length + root.songs.length === 0 : root.kindList.length === 0
        text: MusicApi.limited ? "Spotify pauses Orbit for " + MusicApi.limitLeft + ". This fills in after that." : ({ recent: "Play something and it shows up here", playlist: "You have no playlists yet", album: "Albums you save in Spotify show up here", artist: "Artists you follow in Spotify show up here" })[root.show] }
}
