import QtQuick
import qs.modules.music

// Everything Spotify found for your words ("See all results" in the Ctrl+K box ends here).
Page {
    id: root
    property var results: null
    property string tab: "all"
    readonly property string q: MusicStore.query.trim()
    readonly property bool has: q.length >= 2
    Timer { id: deb; interval: 120
        onTriggered: { const s = root.q; if (s.length >= 2) MusicApi.search(s, r => { if (root && root.q === s) { root.results = r; MusicStore.know(r?.tracks?.items ?? []) } }); else root.results = null } }
    Connections { target: MusicStore; function onQueryChanged() { deb.restart() } }
    Component.onCompleted: { deb.restart(); if (!root.has) box.input.forceActiveFocus() }
    function key(k: string): bool { if (k === "filter") { box.input.forceActiveFocus(); return true } return found.visible && songList.key(k) }
    readonly property var tracks: (results?.tracks?.items ?? []).filter(x => x)
    readonly property var artists: (results?.artists?.items ?? []).filter(x => x)
    readonly property var albums: (results?.albums?.items ?? []).filter(x => x)
    readonly property var lists: (results?.playlists?.items ?? []).filter(x => x)
    readonly property bool all: tab === "all"

    Row {
        spacing: 16
        Field { id: box; width: Math.max(200, Math.min(480, root.width - 520)); icon: "search"; clearable: true; hint: "Songs, artists, albums, playlists"; text: MusicStore.query; onTextChanged: if (text !== MusicStore.query) MusicStore.query = text }
        Tabs { visible: root.has; anchors.verticalCenter: parent.verticalCenter; value: root.tab; onPicked: v => root.tab = v
            model: [{ v: "all", l: "All" }, { v: "songs", l: "Songs" }, { v: "artists", l: "Artists" }, { v: "albums", l: "Albums" }, { v: "playlists", l: "Playlists" }] }
    }
    Label { visible: root.results?.local === true; width: parent.width; height: 20; size: 14; color: OrbitStyle.warning; text: "Spotify pauses Orbit for " + MusicApi.limitLeft + ", so this is only what is saved on this computer" }
    Skeleton { lead: 32; visible: root.has && root.results === null; x: -32; width: parent.width + 64; rows: 6 }

    // ---- nothing typed: what you looked for before
    Column {
        visible: !root.has && MusicStore.searchHistory.length > 0; width: parent.width
        Item { width: parent.width; height: 52
            Label { height: 40; size: 20; text: "What you looked for" }
            PushButton { anchors.right: parent.right; text: "Forget all"; onTapped: MusicStore.clearHistory() } }
        Repeater {
            model: MusicStore.searchHistory
            delegate: Item {
                id: h
                required property string modelData
                width: parent.width; height: 44
                Rectangle { x: -12; width: parent.width + 24; height: 44; radius: OrbitStyle.radius; color: hh.hovered || x1.hovered ? OrbitStyle.hover : "transparent" }
                OrbitIcon { anchors.verticalCenter: parent.verticalCenter; name: "history"; size: 18; color: OrbitStyle.sub }
                Label { x: 32; width: parent.width - 80; height: 44; text: h.modelData }
                Hit { id: hh; anchors.fill: parent; onTapped: box.text = h.modelData }
                IconButton { id: x1; opacity: hh.hovered || hovered ? 1 : 0; anchors { right: parent.right; verticalCenter: parent.verticalCenter } icon: "close"; size: 16; tip: "Forget it"; onTapped: MusicStore.forgetSearch(h.modelData) }
            }
        }
    }
    TileGrid { visible: !root.has && MusicStore.topArtistsList.length > 0; width: parent.width; title: "Artists you play most"; model: MusicStore.topArtistsList; kind: "artist"; big: true; rows: 2 }

    // ---- what was found
    Column {
        id: found
        visible: root.has && (root.all || root.tab === "songs") && root.tracks.length > 0; width: parent.width
        Label { visible: root.all; height: 40; size: 20; text: "Songs" }
        SongList { id: songList; x: -32; width: parent.width + 64; heads: !root.all; songs: root.all ? root.tracks.slice(0, 6) : root.tracks }
    }
    TileGrid { visible: root.has && (root.all || root.tab === "artists") && root.artists.length > 0; width: parent.width; title: root.all ? "Artists" : ""; model: root.artists; kind: "artist"; big: true; rows: root.all ? 1 : 0 }
    TileGrid { visible: root.has && (root.all || root.tab === "albums") && root.albums.length > 0; width: parent.width; title: root.all ? "Albums" : ""; model: root.albums; kind: "album"; big: true; rows: root.all ? 1 : 0 }
    TileGrid { visible: root.has && (root.all || root.tab === "playlists") && root.lists.length > 0; width: parent.width; title: root.all ? "Playlists" : ""; model: root.lists; kind: "playlist"; big: true; rows: root.all ? 1 : 0; sub: l => l?.owner?.display_name ? "Playlist by " + l.owner.display_name : "Playlist" }
    Label { visible: root.has && root.results !== null && (root.all ? root.tracks.length + root.artists.length + root.albums.length + root.lists.length : ({ songs: root.tracks, artists: root.artists, albums: root.albums, playlists: root.lists })[root.tab].length) === 0
        width: parent.width; height: 24; color: OrbitStyle.sub; text: "Nothing found for “" + root.q + "”. Check the spelling or use fewer words." }
}
