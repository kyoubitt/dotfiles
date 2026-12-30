import QtQuick
import Quickshell.Widgets
import qs.modules.music.orbit
import qs.modules.music

// The full Search page. Type in the box at the top (or here arrives from "See all results"): tabs narrow it to
// songs, artists, albums or playlists. With no words typed it shows what you searched before and your top artists.
Flickable {
    id: root
    property var results: null
    property string tab: "all"
    contentHeight: col.implicitHeight + 64
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    readonly property real dpr: Screen.devicePixelRatio
    readonly property string q: MusicStore.query.trim()
    readonly property bool has: q.length >= 2

    Timer { id: deb; interval: 120
        onTriggered: { const s = root.q; if (s.length >= 2) MusicApi.search(s, r => { if (root && root.q === s) { root.results = r; MusicStore.know(r?.tracks?.items ?? []) } }); else root.results = null } }
    Connections { target: MusicStore; function onQueryChanged() { deb.restart() } }
    Component.onCompleted: deb.restart()

    readonly property var tracks: (results?.tracks?.items ?? []).filter(x => x)
    readonly property var artists: (results?.artists?.items ?? []).filter(x => x)
    readonly property var albums: (results?.albums?.items ?? []).filter(x => x)
    readonly property var lists: (results?.playlists?.items ?? []).filter(x => x)
    // the best match: an artist whose name is what you typed, otherwise the first song
    readonly property var best: {
        if (artists.length > 0 && artists[0].name.toLowerCase() === q.toLowerCase()) return { kind: "artist", item: artists[0] }
        if (tracks.length > 0) return { kind: "track", item: tracks[0] }
        if (artists.length > 0) return { kind: "artist", item: artists[0] }
        return null
    }
    readonly property bool wide: width > 940

    // columns for the song rows
    readonly property real avail: Math.max(240, width - 80 - 96 - 40)
    readonly property real titleW: (avail - 16) * 0.58
    readonly property real albumW: (avail - 16) * 0.42
    readonly property real albumX: 80 + titleW + 16

    component Songs: ListView {
        id: sl
        property var rowsModel: []
        width: root.width; height: contentHeight; interactive: false
        model: rowsModel
        // columns from this list's own width (next to the top result it is much narrower than the page)
        readonly property real av: Math.max(200, width - 80 - 224)
        readonly property bool roomy: av > 460           // too narrow for an album column: the title gets it all
        delegate: TrackRow2 {
            required property var modelData
            required property int index
            track: modelData; number: index + 1; showArt: true; showAlbum: sl.roomy; showDate: false
            titleX: 80; titleW: sl.roomy ? (sl.av - 16) * 0.58 : sl.av; albumX: 80 + (sl.av - 16) * 0.58 + 16; albumW: (sl.av - 16) * 0.42
            custom: true           // a click plays this song and then the results under it, like a playlist
            onChosen: MusicApi.playUris(sl.rowsModel.map(t => t.uri), index)
        }
    }

    Column {
        id: col
        x: 0; y: 24; width: root.width; spacing: 28

        // tabs
        Row {
            x: 32; spacing: 8
            Repeater {
                model: [{ v: "all", l: "All" }, { v: "songs", l: "Songs" }, { v: "artists", l: "Artists" }, { v: "albums", l: "Albums" }, { v: "playlists", l: "Playlists" }]
                delegate: Rectangle {
                    id: tb
                    required property var modelData
                    readonly property bool on: root.tab === modelData.v
                    width: tbText.implicitWidth + 28; height: 36; radius: 18
                    color: on ? Qt.rgba(1, 1, 1, 0.20) : (tbh.hovered ? Qt.rgba(1, 1, 1, 0.10) : "transparent")
                    border.width: 1; border.color: on ? Qt.rgba(1, 1, 1, 0.34) : Qt.rgba(1, 1, 1, 0.16)
                    OText { id: tbText; anchors.centerIn: parent; text: tb.modelData.l; font.pixelSize: 13; elide: Text.ElideNone }
                    HoverHandler { id: tbh }
                    TapHandler { onTapped: root.tab = tb.modelData.v }
                }
            }
        }

        OText { visible: root.results?.local === true; x: 32; width: parent.width - 64; height: 20; text: "Spotify is limiting requests (back in " + MusicApi.limitLeft + "): searching only what is saved on this computer"; font.pixelSize: 12; font.weight: Font.Normal; color: "#FFD58A" }

        // while searching: placeholder rows shaped like the results, breathing softly
        Column {
            id: sskel
            visible: root.has && root.results === null; x: 32; width: parent.width - 64; spacing: 0
            Repeater {
                model: 5
                delegate: Item {
                    id: sr
                    required property int index
                    width: sskel.width; height: 56; opacity: 1 - sr.index * 0.12
                    Rectangle { x: 0; anchors.verticalCenter: parent.verticalCenter; width: 40; height: 40; radius: 4; color: Qt.rgba(1, 1, 1, spulse.v) }
                    Rectangle { x: 52; y: 13; width: 180 + (sr.index * 53) % 120; height: 12; radius: 4; color: Qt.rgba(1, 1, 1, spulse.v * 1.2) }
                    Rectangle { x: 52; y: 33; width: 90 + (sr.index * 31) % 60; height: 10; radius: 4; color: Qt.rgba(1, 1, 1, spulse.v * 0.8) }
                }
            }
            QtObject { id: spulse; property real v: 0.06
                SequentialAnimation on v { running: sskel.visible; loops: Animation.Infinite
                    NumberAnimation { to: 0.11; duration: 700; easing.type: Easing.InOutSine }
                    NumberAnimation { to: 0.06; duration: 700; easing.type: Easing.InOutSine } } }
        }

        // ---- nothing typed yet
        Column {
            visible: !root.has; x: 32; width: parent.width - 64; spacing: 16
            OText { visible: MusicStore.searchHistory.length > 0; height: 16; text: "RECENT SEARCHES"; font.pixelSize: 11; font.letterSpacing: 1.2; color: Qt.rgba(1, 1, 1, 0.5) }
            Flow {
                visible: MusicStore.searchHistory.length > 0; width: parent.width; spacing: 8
                Repeater {
                    model: MusicStore.searchHistory
                    delegate: Rectangle {
                        id: hc
                        required property string modelData
                        width: hcRow.implicitWidth + 28; height: 36; radius: 18
                        color: hch.hovered ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, 0.07); border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.14)
                        Row { id: hcRow; anchors.centerIn: parent; spacing: 8
                            OrbitIcon { anchors.verticalCenter: parent.verticalCenter; name: "history"; size: 16; color: Qt.rgba(1, 1, 1, 0.6) }
                            OText { anchors.verticalCenter: parent.verticalCenter; text: hc.modelData; font.pixelSize: 13; elide: Text.ElideNone } }
                        HoverHandler { id: hch }
                        TapHandler { onTapped: MusicStore.query = hc.modelData }
                    }
                }
            }
            Rectangle {
                visible: MusicStore.searchHistory.length > 0; height: 32; width: clrT.implicitWidth + 32; radius: 16
                color: clrH.hovered ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(1, 1, 1, 0.08); border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.22)
                Row { anchors.centerIn: parent; spacing: 6
                    OrbitIcon { anchors.verticalCenter: parent.verticalCenter; name: "delete"; size: 16; color: "#FFFFFF" }
                    OText { id: clrT; anchors.verticalCenter: parent.verticalCenter; text: "Clear history"; font.pixelSize: 12; elide: Text.ElideNone } }
                HoverHandler { id: clrH }
                TapHandler { onTapped: MusicStore.clearHistory() }
            }
            OText { visible: MusicStore.searchHistory.length === 0; height: 24; text: "Type in the box above to search songs, artists, albums and playlists"; font.pixelSize: 14; font.weight: Font.Normal; color: Qt.rgba(1, 1, 1, 0.55) }
        }
        Shelf2 { visible: !root.has && MusicStore.topArtistsList.length > 0; x: 32; width: parent.width - 64; label: "Your top artists"; title: "Jump to an artist"; model: MusicStore.topArtistsList; kind: "artist" }

        // ---- results: All
        Item {
            visible: root.has && root.tab === "all" && root.best !== null
            width: parent.width; height: Math.max(topCard.height, songsAll.height + 44)
            Rectangle {
                id: topCard
                x: 32; width: root.wide ? 360 : parent.width - 64; height: 208; radius: 24
                color: tch.hovered ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(1, 1, 1, 0.07)
                Behavior on color { ColorAnimation { duration: 120 } }
                border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.10)
                readonly property bool isArtist: root.best?.kind === "artist"
                OText { x: 24; y: 16; height: 20; text: "Top result"; font.pixelSize: 16; font.weight: Font.Bold }
                ClippingRectangle {
                    x: 24; y: 44; width: 96; height: 96; radius: topCard.isArtist ? 48 : 12; color: Qt.rgba(1, 1, 1, 0.08)
                    Image { anchors.fill: parent; source: CoverCache.src(MusicStore.artOf(root.best?.item, true)); sourceSize: Qt.size(Math.ceil(96 * root.dpr), Math.ceil(96 * root.dpr)); fillMode: Image.PreserveAspectCrop; asynchronous: true; smooth: true; mipmap: true; cache: true }
                }
                OText { x: 24; y: 148; width: parent.width - 120; height: 34; text: root.best?.item?.name ?? ""; font.pixelSize: 28; font.weight: Font.Bold }
                OText { x: 24; y: 180; width: parent.width - 120; height: 20; text: topCard.isArtist ? "Artist" : "Song · " + MusicStore.artistsOf(root.best?.item); font.pixelSize: 13; font.weight: Font.Normal; color: Qt.rgba(1, 1, 1, 0.6) }
                HoverHandler { id: tch; cursorShape: Qt.PointingHandCursor }
                Rectangle {
                    // Spotify's green play button rises in when you hover the card
                    x: parent.width - 24 - 52; y: parent.height - 24 - 52 + (tch.hovered ? 0 : 8); width: 52; height: 52; radius: 26; color: "#1ED760"
                    opacity: tch.hovered ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: 120 } }
                    Behavior on y { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                    OrbitIcon { anchors.centerIn: parent; name: "play_arrow"; fill: 1; size: 30; color: "#000000" }
                    Hit { anchors.fill: parent; onTapped: { if (topCard.isArtist) MusicStore.playCard(root.best.item); else { Playback.optimistic(root.best.item.name, MusicStore.artistsOf(root.best.item), MusicStore.artOf(root.best.item, true)); MusicApi.play(root.best.item.uri, false, "") } } }
                }
                TapHandler { onTapped: { if (topCard.isArtist) MusicStore.go("artist", root.best.item); else if (root.best?.item?.album) MusicStore.go("album", root.best.item.album) } }
            }
            Column {
                visible: root.wide
                x: 32 + 360 + 24 - 32; width: parent.width - (32 + 360 + 24 - 32) - 0; spacing: 4
                OText { x: 32; height: 16; text: "SONGS"; font.pixelSize: 11; font.letterSpacing: 1.2; color: Qt.rgba(1, 1, 1, 0.5) }
                Songs { id: songsAll; rowsModel: root.tracks.slice(0, 5); x: 0; width: parent.width }
            }
        }
        // narrow window: the songs come under the top result
        Column {
            visible: root.has && root.tab === "all" && !root.wide && root.tracks.length > 0; width: parent.width; spacing: 4
            OText { x: 32; height: 16; text: "SONGS"; font.pixelSize: 11; font.letterSpacing: 1.2; color: Qt.rgba(1, 1, 1, 0.5) }
            Songs { rowsModel: root.tracks.slice(0, 5) }
        }
        Shelf2 { visible: root.has && root.tab === "all" && root.artists.length > 0; x: 32; width: parent.width - 64; label: "Artists"; title: "Artists"; model: root.artists; kind: "artist" }
        Shelf2 { visible: root.has && root.tab === "all" && root.albums.length > 0; x: 32; width: parent.width - 64; label: "Albums"; title: "Albums"; model: root.albums; kind: "album" }
        Shelf2 { visible: root.has && root.tab === "all" && root.lists.length > 0; x: 32; width: parent.width - 64; label: "Playlists"; title: "Playlists"; model: root.lists; kind: "playlist" }

        // ---- results: one kind at a time
        Songs { visible: root.has && root.tab === "songs"; rowsModel: root.tracks }
        Flow {
            visible: root.has && root.tab !== "all" && root.tab !== "songs"; x: 32; width: parent.width - 64; spacing: 20
            Repeater {
                model: root.tab === "artists" ? root.artists : (root.tab === "albums" ? root.albums : root.lists)
                delegate: Card2 { required property var modelData; item: modelData; kind: root.tab === "artists" ? "artist" : (root.tab === "albums" ? "album" : "playlist") }
            }
        }
        OText { visible: root.has && root.results !== null && root.tracks.length + root.artists.length + root.albums.length + root.lists.length === 0; x: 32; height: 24; text: "No results for \"" + root.q + "\""; font.pixelSize: 14; font.weight: Font.Normal; color: Qt.rgba(1, 1, 1, 0.55) }
    }
}
