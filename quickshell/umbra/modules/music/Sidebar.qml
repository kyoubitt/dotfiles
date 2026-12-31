import QtQuick
import qs.modules.music

// Where you can go: search and pages, then your playlists, albums or artists. The open page has a
// soft fill. As a narrow strip it shows only covers, with their names in tips.
Rectangle {
    id: root
    readonly property bool wide: MusicStore.libShown
    width: wide ? 296 : 92
    color: OrbitStyle.side

    // one row of it: an icon or a cover, a name, something at the end
    component Entry: Item {
        id: en
        property string label
        property string icon: ""
        property bool here: false
        property bool lit: false                       // what is playing
        property bool dim: false
        property bool target: false                    // songs are held over it
        property string end: ""
        property string endIcon: ""
        property alias hovered: hit.hovered
        property Component pic: null
        signal tapped()
        signal asked(point at)
        x: 8; width: root.width - 16; height: root.wide ? 46 : 52
        Rectangle { anchors.fill: parent; radius: OrbitStyle.radius; color: en.target ? Qt.alpha(OrbitStyle.accent, 0.35) : en.here ? OrbitStyle.picked : hit.hovered ? OrbitStyle.hover : "transparent" }
        OrbitIcon { visible: en.icon !== ""; x: root.wide ? 13 : 26; anchors.verticalCenter: parent.verticalCenter; name: en.icon; size: root.wide ? 22 : 24; color: en.here ? OrbitStyle.text : OrbitStyle.sub }
        Loader { x: root.wide ? 8 : 22; anchors.verticalCenter: parent.verticalCenter; sourceComponent: en.pic }
        Label { visible: root.wide; x: 54; width: parent.width - x - (en.end !== "" || en.endIcon !== "" ? ends.width + 14 : 8); height: parent.height; text: en.label; color: en.lit ? (en.here ? OrbitStyle.accentPicked : OrbitStyle.accent) : en.here ? OrbitStyle.text : en.dim ? OrbitStyle.faint : OrbitStyle.sub }
        Item { id: ends; visible: root.wide; anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter } width: Math.max(endText.implicitWidth, endPic.visible ? 18 : 0); height: 20
            Label { id: endText; height: 20; size: 14; text: en.end; color: OrbitStyle.faint; elide: Text.ElideNone }
            OrbitIcon { id: endPic; visible: en.endIcon !== ""; anchors { right: parent.right; verticalCenter: parent.verticalCenter } name: en.endIcon; size: 18; color: en.lit ? (en.here ? OrbitStyle.accentPicked : OrbitStyle.accent) : OrbitStyle.faint } }
        Hit { id: hit; anchors.fill: parent; tip: root.wide ? "" : en.label; onTapped: en.tapped() }
        TapHandler { acceptedButtons: Qt.RightButton; onTapped: e => en.asked(en.mapToItem(null, e.position.x, e.position.y)) }
    }

    Column {
        id: nav
        y: 12; width: parent.width
        Entry { label: "Search"; icon: "search"; end: "Ctrl K"; here: MusicStore.page === "search"; onTapped: MusicStore.commandOpen = true }
        Entry { label: "Home"; icon: "home"; here: MusicStore.page === "home"; onTapped: MusicStore.go("home", null) }
        Entry { label: "Liked Songs"; icon: "favorite"; here: MusicStore.page === "liked"; onTapped: MusicStore.go("liked", null); target: heart.containsDrag
            DropArea { id: heart; anchors.fill: parent; enabled: MusicStore.dragging; keys: ["orbit-tracks"]; onDropped: MusicStore.likeTracks(MusicStore.dragTracks) } }
        Entry { label: "Stats"; icon: "bar_chart"; here: MusicStore.page === "stats"; onTapped: MusicStore.go("stats", null) }
    }

    // ---- the library: one kind at a time, as covers or as rows. The narrow strip has them all under each other
    readonly property bool strip: !wide
    readonly property string kind: MusicStore.dragging ? "playlist" : MusicStore.libTab      // held songs go to a playlist, so those are what you see
    readonly property bool covers: wide && MusicStore.libCovers && !MusicStore.dragging      // (as rows: more of them to drop on)
    readonly property string sort: MusicStore.libSort === "added" && kind !== "album" ? "recent" : MusicStore.libSort     // only albums say when you saved them
    readonly property var sorts: ({ recent: "Recent", az: "A to Z", added: "Recently added" })
    readonly property string wanted: MusicStore.dragging ? "" : find.text.trim().toLowerCase()
    readonly property var things: {
        const all = MusicStore.libraryItems
        if (root.strip) return all
        let l = all.filter(x => x.kind === root.kind)
        if (root.wanted !== "") l = l.filter(x => ((x.item.name ?? "") + (x.kind === "album" ? " " + MusicStore.artistsOf(x.item) : "")).toLowerCase().includes(root.wanted))
        if (root.sort === "recent") return l
        const saved = {}
        if (root.sort === "added") MusicStore.savedAlbums.forEach((al, i) => saved[al.id] = i)
        const pin = x => MusicStore.isPinned(x.item.id) ? 0 : 1
        return l.sort((p, q) => pin(p) - pin(q) || (root.sort === "added" ? (saved[p.item.id] ?? 999) - (saved[q.item.id] ?? 999) : (p.item.name ?? "").localeCompare(q.item.name ?? "")) || p.i - q.i)
    }
    // a new list starts at the top; the same one with something changed stays where you scrolled
    property string filled: ""
    function fill(): void {
        const now = [root.kind, root.sort, root.wanted, root.covers, root.strip].join("|"), same = now === root.filled, v = root.covers ? grid : list, y = v.contentY - v.originY
        root.filled = now
        grid.model = root.covers ? root.things : []; list.model = root.covers ? [] : root.things
        v.forceLayout()
        v.contentY = v.originY + (same ? Math.max(0, Math.min(y, v.contentHeight - v.height)) : 0)
    }
    onThingsChanged: Qt.callLater(root.fill)
    onCoversChanged: Qt.callLater(root.fill)
    Component.onCompleted: root.fill()

    property bool making: false
    // a new playlist, opened with its details so it can be named right away
    function create(): void {
        if (root.making) return
        root.making = true
        const name = "My Playlist #" + (MusicStore.lists.filter(l => l?.owner?.id === MusicStore.me?.id).length + 1)
        MusicApi.newPlaylist(name, p => {
            root.making = false
            if (!p) { MusicStore.tell("Couldn't make a playlist (Spotify said no)"); return }
            MusicStore.lists = [p].concat(MusicStore.lists)               // shows at once, before the library reloads
            MusicStore.load(); MusicStore.go("playlist", p); MusicStore.editList = p
        })
    }
    // a playlist, an album or an artist: a cover with its name under it, a row, or only the cover in the strip.
    // A click opens it, the round button plays it, songs can be dropped on your own playlists
    component Thing: Item {
        id: th
        required property var modelData
        required property int index
        property bool card: false
        readonly property string kind: modelData.kind
        readonly property var item: modelData.item
        readonly property string uri: item?.uri ?? ""
        readonly property bool lit: uri !== "" && (MusicStore.ctx?.uri === uri || MusicStore.fromUri === uri)
        readonly property bool playing: MusicStore.playingContext(uri)
        readonly property bool here: MusicStore.page === kind && (MusicStore.arg?.id ?? "") === item?.id
        readonly property bool pinned: MusicStore.isPinned(item?.id ?? "")
        readonly property color ink: lit ? (here ? OrbitStyle.accentPicked : OrbitStyle.accent) : MusicStore.isHidden(item?.id ?? "") ? OrbitStyle.faint : OrbitStyle.text
        readonly property string mark: playing ? "volume_up" : pinned ? "keep" : ""
        readonly property int songs: item?.tracks?.total ?? item?.items?.total ?? -1
        readonly property string sub: kind === "artist" ? "Artist" : kind === "album" ? MusicStore.artistsOf(item) : songs >= 0 ? songs + (songs === 1 ? " song" : " songs") : item?.owner?.display_name ? "By " + item.owner.display_name : "Playlist"
        readonly property real art: card ? width - 16 : root.strip ? 60 : 48

        Rectangle { x: root.strip ? 8 : 0; width: parent.width - 2 * x; height: parent.height; radius: OrbitStyle.radius
            color: drop.containsDrag ? Qt.alpha(OrbitStyle.accent, 0.35) : th.here ? OrbitStyle.picked : hov.hovered ? OrbitStyle.hover : "transparent" }
        Cover { x: root.strip ? 16 : 8; y: th.card ? 8 : Math.round((parent.height - height) / 2); size: th.art; round: th.kind === "artist"; icon: th.kind === "artist" ? "person" : "music_note"; url: MusicStore.artOf(th.item, true) }
        Label { visible: !root.strip; x: th.card ? 8 : 68; y: th.card ? th.art + 14 : 8; width: parent.width - x - (th.card ? 8 : hov.hovered ? 52 : th.mark !== "" ? 38 : 8); height: 22; size: th.card ? 15 : 16; text: th.item?.name ?? ""; color: th.ink }
        Label { visible: !root.strip; x: th.card ? 8 : 68; y: th.card ? th.art + 36 : 30; width: parent.width - x - (th.card ? 8 : hov.hovered ? 52 : 38); height: 20; size: 14; text: th.sub; color: OrbitStyle.faint }

        // playing now, or pinned: on a cover it has a dark ground of its own
        Rectangle {
            visible: !root.strip && th.mark !== "" && (th.card || !hov.hovered)
            x: parent.width - width - (th.card ? 14 : 8); y: th.card ? 14 : Math.round((parent.height - height) / 2); width: 26; height: 26; radius: 6
            color: th.card ? Qt.rgba(0, 0, 0, 0.62) : "transparent"
            OrbitIcon { anchors.centerIn: parent; name: th.mark; size: 18; color: th.card ? "#ffffff" : th.playing ? th.ink : OrbitStyle.faint }
        }
        HoverHandler { id: hov; enabled: !MusicStore.dragging; cursorShape: Qt.PointingHandCursor
            onHoveredChanged: { if (hovered) warm.restart(); else warm.stop(); if (root.strip) { if (hovered) MusicStore.showTip(th, th.item?.name ?? ""); else MusicStore.hideTip(th) } } }
        Component.onDestruction: MusicStore.hideTip(th)
        // resting on it asks for its songs ahead, so the click opens it filled in
        Timer { id: warm; interval: 180; onTriggered: if (th.kind !== "artist") MusicApi.warm(th.kind, th.item?.id ?? "") }
        TapHandler { onTapped: { MusicStore.hideTip(th); find.input.focus = false; MusicStore.go(th.kind, th.item) } }
        TapHandler { acceptedButtons: Qt.RightButton; onTapped: e => { const p = th.mapToItem(null, e.position.x, e.position.y); MusicStore.openListMenu(th.kind, th.item, p.x, p.y) } }
        Rectangle {
            visible: !root.strip && hov.hovered && th.uri !== ""
            width: th.card ? 40 : 36; height: width; radius: width / 2
            x: parent.width - width - (th.card ? 16 : 8); y: th.card ? th.art - height : Math.round((parent.height - height) / 2)
            color: play.hovered ? Qt.lighter(OrbitStyle.button, 1.08) : OrbitStyle.button
            OrbitIcon { anchors.centerIn: parent; name: th.playing ? "pause" : "play_arrow"; fill: 1; size: 20; color: OrbitStyle.ink }
            Hit { id: play; anchors.fill: parent; onTapped: MusicStore.playCard(th.item) }
        }
        DropArea { id: drop; anchors.fill: parent; enabled: MusicStore.dragging && th.kind === "playlist" && MusicStore.canEdit(th.item); keys: ["orbit-tracks"]; onDropped: MusicStore.addTracksTo(th.item, MusicStore.dragTracks) }
    }

    Item {
        id: head
        visible: root.wide; y: nav.y + nav.height + 12; x: 8; width: parent.width - 16; height: visible ? 84 : 0
        Tabs { height: 36; pad: 18; size: 15; spacing: 2; model: [{ v: "playlist", l: "Playlists" }, { v: "album", l: "Albums" }, { v: "artist", l: "Artists" }]; value: root.kind; onPicked: v => { find.text = ""; MusicStore.libTab = v } }
        IconButton { visible: root.kind === "playlist"; anchors.right: parent.right; y: -2; icon: "add"; size: 20; tip: "New playlist"; enabledish: !root.making; onTapped: { find.text = ""; root.create() } }
        // while you type, the field has the whole line
        Field { id: find; readonly property bool busy: input.activeFocus || text !== ""
            y: 40; width: busy ? parent.width : sorted.x - 4; height: 36; plain: true; icon: "search"; clearable: true; hint: "Find" }
        Rectangle { id: sorted; visible: !find.busy; y: 40; anchors { right: look.left; rightMargin: 2 } width: sortName.implicitWidth + 36; height: 36; radius: OrbitStyle.radius; color: sortHit.hovered ? OrbitStyle.hover : "transparent"
            Label { id: sortName; x: 10; height: parent.height; size: 14; text: root.sorts[root.sort]; color: sortHit.hovered ? OrbitStyle.text : OrbitStyle.sub; elide: Text.ElideNone }
            OrbitIcon { anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter } name: "expand_more"; size: 16; color: OrbitStyle.sub }
            Hit { id: sortHit; anchors.fill: parent; onTapped: { const p = sorted.mapToItem(null, 0, sorted.height + 4); MusicStore.menu = { type: "sort", kind: root.kind, now: root.sort, x: p.x, y: p.y } } } }
        IconButton { id: look; visible: !find.busy; anchors.right: parent.right; y: 38; icon: MusicStore.libCovers ? "list" : "grid_view"; size: 20; tip: MusicStore.libCovers ? "Show as rows" : "Show as covers"; onTapped: MusicStore.libCovers = !MusicStore.libCovers }
    }
    readonly property real top0: head.y + head.height + (wide ? 4 : 0)
    ListView {
        id: list
        visible: !root.covers
        x: root.strip ? 0 : 8; y: root.top0; width: parent.width - 2 * x; height: foot.y - y - 4
        clip: true; boundsBehavior: Flickable.StopAtBounds; cacheBuffer: 400
        delegate: Thing {
            // in the strip a little room between playlists, albums and artists
            readonly property bool first: root.strip && index > 0 && (root.things[index - 1]?.kind ?? kind) !== kind
            width: ListView.view?.width ?? 0; height: root.strip ? 74 : 60
            Rectangle { visible: parent.first; x: 34; width: 24; height: 1; color: OrbitStyle.track }
        }
    }
    GridView {
        id: grid
        visible: root.covers
        x: 8; y: root.top0; width: parent.width - 16; height: foot.y - y - 4
        clip: true; boundsBehavior: Flickable.StopAtBounds; cacheBuffer: 400
        cellWidth: width / 2; cellHeight: cellWidth - 16 + 66
        delegate: Item { id: cell; required property var modelData; required property int index
            width: grid.cellWidth; height: grid.cellHeight
            Thing { x: 1; width: parent.width - 2; height: parent.height - 4; card: true; modelData: cell.modelData; index: cell.index } }
    }
    Label { visible: root.wide && root.things.length === 0; x: 16; y: root.top0 + 4; width: parent.width - 32; height: implicitHeight; wrapMode: Text.Wrap; size: 14; color: OrbitStyle.sub
        readonly property string word: ({ playlist: "playlists", album: "albums", artist: "artists" })[root.kind] ?? ""
        text: root.wanted !== "" ? "Nothing called “" + find.text.trim() + "” in your " + word
            : MusicStore.cachedAt > 0 ? (root.kind === "playlist" ? "No playlists yet. The + makes one." : root.kind === "album" ? "Albums you save show up here" : "Artists you follow show up here")
            : MusicApi.limited ? "Loads when the pause is over" : "Your library is loading" }

    // ---- Spotify's rate limit while it lasts
    Column {
        id: foot
        width: parent.width; y: parent.height - height - 8
        Entry { visible: MusicApi.limited; label: "Spotify pauses Orbit, " + MusicApi.limitLeft; icon: "schedule"
            Hit { anchors.fill: parent; tip: "Spotify asked Orbit to slow down, so you see saved copies. Click to try now"; onTapped: { MusicApi.clearLimit(); MusicStore.load(true); MusicStore.tell("Trying Spotify again") } } }
    }
}
