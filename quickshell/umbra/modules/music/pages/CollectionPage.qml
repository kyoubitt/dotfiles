import QtQuick
import qs.modules.music

// A playlist, an album, an artist or Liked Songs, one page for all four: the cover, the name and what you can do with
// it on top, then the songs (only the rows on screen exist), and for artists and albums more albums underneath. When you
// scroll, the top shrinks to one line that keeps Play and the name, and the column names stay.
Item {
    id: root
    objectName: "collection"
    readonly property string kind: MusicStore.page            // playlist | album | artist | liked
    property var item: MusicStore.arg
    property var tracks: []
    property var info: null
    property int total: 0
    property var albums: []
    property string sortKey: ""
    property int dir: 1
    property string filter: ""
    readonly property string uri: kind === "liked" ? "" : (item?.uri ?? "")
    readonly property bool isArtist: kind === "artist"

    // ---- what the frame asks of a page: its scrolling part, and its top (which it colours)
    readonly property Flickable flick: list
    readonly property int bigH: 296
    readonly property int smallH: 68
    readonly property real scrolled: Math.max(0, list.contentY - list.originY)
    readonly property bool small: scrolled > bigH - smallH - 24
    readonly property real headH: Math.max(smallH, bigH - scrolled)
    readonly property int barH: small ? smallH : OrbitStyle.bar
    readonly property color headColor: OrbitStyle.headOf(tint.average)
    // the window's buttons stand over this page when no panel is open
    readonly property bool underButtons: MusicStore.panel === "" || MusicStore.narrow
    CoverTint { id: tint; url: root.art }

    // new songs (the next page of them, a fresh copy, one moved or gone): the list starts over, so it is put back where it was
    function put(t: var): void {
        const y = root.scrolled
        root.tracks = t
        if (y < 1) return
        list.forceLayout()
        list.contentY = list.originY + Math.min(y, Math.max(0, list.contentHeight - list.height))
    }

    // ---- selecting songs (Ctrl+click one, Shift+click a run) and dragging them
    property var sel: ({})                  // row index -> true
    property int anchorIdx: -1
    readonly property int selCount: Object.keys(sel).length
    readonly property var selTracks: Object.keys(sel).map(k => parseInt(k)).sort((a, b) => a - b).map(i => rows[i]).filter(t => t)
    function clearSel(): void { root.sel = ({}); root.anchorIdx = -1 }
    function toggleSel(i: int): void { const s = Object.assign({}, root.sel); if (s[i]) delete s[i]; else s[i] = true; root.sel = s; root.anchorIdx = i }
    function rangeSel(i: int): void {
        const a = root.anchorIdx < 0 ? i : root.anchorIdx
        const s = Object.assign({}, root.sel)
        for (let k = Math.min(a, i); k <= Math.max(a, i); k++) s[k] = true
        root.sel = s
        if (root.anchorIdx < 0) root.anchorIdx = i
    }
    onFilterChanged: clearSel()
    onSortKeyChanged: clearSel()
    onDirChanged: clearSel()
    onSelCountChanged: MusicStore.hasSelection = root.selCount > 0
    Component.onDestruction: MusicStore.hasSelection = false
    Connections { target: MusicStore; function onClearSelection() { root.clearSel() }
        // songs added / removed from this playlist elsewhere (the picker, drag and drop): show the change
        function onListChanged(id) { if (root.kind === "playlist" && root.item?.id === id) reloadSoon.restart() } }
    Timer { id: reloadSoon; interval: 700; onTriggered: MusicApi.playlistItems(root.item?.id, t => { if (root) root.put(t) }, t => { if (root) root.put(t) }) }
    // your own playlist, in its own order (not sorted or filtered): songs can be moved by dragging
    readonly property bool canReorder: kind === "playlist" && MusicStore.canEdit(info ?? item) && sortKey === "" && filter.length === 0
    readonly property bool mineList: kind === "playlist" && MusicStore.canEdit(info ?? item)

    property int dragFrom: -1
    property int dropAt: -1                 // insert before this row (rows.length = at the end), -1 = not over the list
    property point dragPos: Qt.point(0, 0)
    function startDrag(i: int): void {
        const tr = root.sel[i] ? root.selTracks : [root.rows[i]]
        MusicStore.dragTracks = tr
        MusicStore.dragging = true
        root.dragFrom = (tr.length === 1) ? i : -1          // several at once: onto a playlist only
    }
    function moveDrag(p: point): void {
        root.dragPos = p
        if (!root.canReorder || root.dragFrom < 0) { root.dropAt = -1; return }
        const lp = list.mapFromItem(null, p.x, p.y)
        if (lp.x < 0 || lp.x > list.width || lp.y < 0 || lp.y > list.height) { root.dropAt = -1; return }
        let i = list.indexAt(lp.x, lp.y + list.contentY)
        if (i < 0) { root.dropAt = lp.y + list.contentY > list.contentHeight + list.originY - 120 ? root.rows.length : -1; return }
        const it = list.itemAtIndex(i)
        if (it && (lp.y + list.contentY) > it.y + it.height / 2) i++
        root.dropAt = i
        // near the top or bottom edge: keep scrolling
        scroller.dir = lp.y < 60 ? -1 : (lp.y > list.height - 60 ? 1 : 0)
    }
    function endDrag(): void {
        scroller.dir = 0
        const g = ghost
        if (g.Drag.target) g.Drag.drop()                       // over a playlist in the sidebar: it takes them
        else if (root.dropAt >= 0 && root.dragFrom >= 0) root.moveTrack(root.dragFrom, root.dropAt)
        MusicStore.dragging = false
        root.dragFrom = -1; root.dropAt = -1
        Qt.callLater(() => { MusicStore.dragTracks = [] })
    }
    function moveTrack(from: int, before: int): void {
        if (before === from || before === from + 1) return
        const old = root.tracks
        const arr = old.slice(); const t = arr.splice(from, 1)[0]
        arr.splice(before > from ? before - 1 : before, 0, t)
        root.put(arr)
        MusicApi.moveInPlaylist(root.item.id, from, before, ok => { if (!ok) { root.put(old); MusicStore.tell("Couldn't move it") } })
    }
    Timer { id: scroller; property int dir: 0; interval: 30; repeat: true; running: dir !== 0 && MusicStore.dragging
        onTriggered: { list.contentY = Math.max(list.originY, Math.min(list.contentY + dir * 14, list.contentHeight + list.originY - list.height)); root.moveDrag(root.dragPos) } }


    // ---- the keyboard: up and down through the songs, and what a key does with the picked ones (see Frame.key)
    property int cursor: -1
    function pickRow(i: int, grow: bool): void {
        if (root.rows.length === 0) return
        i = Math.max(0, Math.min(root.rows.length - 1, i))
        const s = {}
        if (grow) { const a = root.anchorIdx < 0 ? i : root.anchorIdx; for (let k = Math.min(a, i); k <= Math.max(a, i); k++) s[k] = true; root.sel = s; root.anchorIdx = a }
        else { s[i] = true; root.sel = s; root.anchorIdx = i }
        root.cursor = i
    }
    function key(k: string): bool {
        if (k === "down" || k === "up" || k === "growdown" || k === "growup") {
            const d = k.endsWith("down") ? 1 : -1
            root.pickRow(root.cursor < 0 ? (root.playingIndex >= 0 && root.playingInView ? root.playingIndex : 0) : root.cursor + d, k.startsWith("grow"))
            list.positionViewAtIndex(root.cursor, ListView.Contain)
            return true
        }
        if (k === "filter") { if (root.isArtist) return false; find.input.forceActiveFocus(); return true }
        if (k === "all") { const s = {}; root.rows.forEach((t, i) => s[i] = true); root.sel = s; root.anchorIdx = 0; return true }
        if (root.selCount === 0) return false
        if (k === "play") { const i = Math.min(...Object.keys(root.sel).map(x => parseInt(x))), t = root.rows[i]; if (!t) return false; Playback.optimistic(t.name ?? "", MusicStore.artistsOf(t), MusicStore.artOf(t, true)); root.playFrom(i) }
        else if (k === "queue") root.queuePicked()
        else if (k === "add") root.addPicked()
        else if (k === "remove") { if (!root.mineList) return false; root.removePicked() }
        else if (k === "menu") { const it = list.itemAtIndex(root.cursor); if (it) root.menuFor(root.cursor, it.mapToItem(null, 72, 34)) }
        else return false
        return true
    }
    onRowsChanged: if (root.cursor >= root.rows.length) root.cursor = -1

    function addPicked(): void { const t = root.selTracks; if (t.length === 0) return; MusicStore.pickMany = t; MusicStore.pickTrack = t[0] }
    function queuePicked(): void { const t = root.selTracks; if (t.length === 0) return; MusicStore.know(t); for (const x of t) MusicApi.queue(x.uri); MusicStore.tell(t.length === 1 ? "Added to the queue" : "Added " + t.length + " songs to the queue"); if (t.length > 1) root.clearSel() }
    function removePicked(): void {
        const t = root.selTracks, uris = t.map(x => x.uri), old = root.tracks, id = root.item.id
        if (t.length === 0) return
        root.put(root.tracks.filter(x => !uris.includes(x.uri))); root.clearSel()
        MusicApi.removeManyFromPlaylist(id, uris, ok => {
            if (ok) MusicStore.tellAction("Removed " + (t.length === 1 ? t[0].name : t.length + " songs"), "Undo", () => { MusicApi.addManyToPlaylist(id, uris, null); if (root) root.put(old) })
            else { if (root) root.put(old); MusicStore.tell("Couldn't remove " + (t.length === 1 ? "it" : "them")) }
        })
    }
    // the song's menu; with more than one picked it is about all of them
    function menuFor(i: int, p: point): void {
        if (!root.sel[i]) root.pickRow(i, false)
        const many = root.selTracks
        MusicStore.songMenu(root.rows[i], p.x, p.y, { many: many.length > 1 ? many : [], play: () => root.playFrom(i), queue: () => root.queuePicked(), add: () => root.addPicked(),
            remove: root.mineList ? () => root.removePicked() : null, from: root.titleText })
    }

    // grey rows stand in for the songs until they arrive (or for 10 s at most)
    property bool loaded: false
    property bool started: false            // the songs list is also "changed" once while the page is being built: not a load
    onTracksChanged: { if (!Array.isArray(root.tracks)) { root.tracks = []; return } if (root.started) root.loaded = true; MusicStore.know(root.tracks); if (root.kind === "playlist" && root.item?.id) MusicStore.noteListTracks(root.item.id, root.tracks.map(t => t?.uri).filter(u => u)) }   // a failed load hands back nothing: show it empty, never crash
    Timer { running: !root.loaded; interval: 10000; onTriggered: root.loaded = true }
    // the grey placeholder rows only show when the songs take a moment: a saved page fills in with no flash of them
    property bool slow: false
    Timer { running: !root.loaded; interval: 120; onTriggered: root.slow = true }

    Component.onCompleted: {
        root.started = true
        if (kind === "playlist") {
            MusicApi.playlist(item?.id, j => { if (root) root.info = j })
            MusicApi.playlistItems(item?.id, t => { if (root) root.put(t) }, t => { if (root) root.put(t) })
        } else if (kind === "album") {
            MusicApi.album(item.id, (j, t) => { if (!root) return; root.info = j; root.put(t) })
        } else if (kind === "liked") {
            MusicApi.liked((t, n) => { if (!root) return; root.put(t); root.total = n })     // (fills in page by page)
        } else if (kind === "artist") {
            MusicApi.artist(item.id, j => { if (root) root.info = j })
            MusicApi.artistTop(item.id, t => {
                if (!root) return
                if (t) root.put(t)
                else MusicApi.search("artist:\"" + item.name + "\"", r => { if (root) root.put((r?.tracks?.items ?? []).filter(x => x).slice(0, 8)) })
            })
            MusicApi.artistAlbums(item.id, a => { if (root) root.albums = a })
        }
    }


    readonly property string art: kind === "liked" ? "" : MusicStore.artOf(info ?? item, true)
    readonly property string titleText: kind === "liked" ? "Liked Songs" : (item?.name || info?.name || "")
    function count(n: int, one: string, more: string): string { return Number(n).toLocaleString(Qt.locale(), "f", 0) + " " + (n === 1 ? one : more) }
    readonly property string lengthText: {
        const m = Math.round(root.tracks.reduce((a, t) => a + (t?.duration_ms ?? 0), 0) / 60000)
        return m < 1 ? "" : m < 60 ? m + " min" : Math.floor(m / 60) + " h" + (m % 60 ? " " + (m % 60) + " min" : "")
    }
    readonly property string subText: {
        const n = root.kind === "liked" ? Math.max(root.total, root.tracks.length) : root.tracks.length, songs = n > 0 ? root.count(n, "song", "songs") : "", o = root.info ?? root.item
        if (root.isArtist) return root.info?.followers ? root.count(root.info.followers.total, "follower", "followers") : "Artist"
        const by = root.kind === "playlist" ? (o?.owner?.display_name ?? "") : root.kind === "album" ? MusicStore.artistsOf(o) : ""
        return [by, root.kind === "album" ? (o?.release_date ?? "").slice(0, 4) : "", songs, root.tracks.length >= n ? root.lengthText : ""].filter(x => x !== "").join(", ")
    }
    readonly property string fromKey: kind === "liked" ? "liked" : uri
    readonly property bool nowPlayingHere: MusicStore.playingContext(fromKey)
    readonly property bool mine: kind === "playlist" && MusicStore.canEdit(info ?? item)

    function playAll(): void {
        if (nowPlayingHere) { Playback.toggle(); return }                     // playing from here already: pause
        if (MusicStore.fromUri === fromKey && fromKey !== "") { Playback.toggle(); return }   // paused from here: resume
        // the songs on the page, in the order shown (sorted / filtered too); shuffle on: from a random one
        const us = rows.filter(t => t?.uri && !t.is_local).map(t => t.uri)
        if (us.length > 0) {
            const k = MusicStore.shuffle ? Math.floor(Math.random() * us.length) : 0
            const t0 = rows.find(t => t?.uri === us[k]); Playback.optimistic(t0?.name ?? "", MusicStore.artistsOf(t0), MusicStore.artOf(t0, true))
            MusicApi.playUris(us, k); MusicStore.fromUri = fromKey; MusicStore.fromItem = { kind: kind, item: info?.name ? Object.assign({}, item, info) : item }; return
        }
        MusicStore.playCard(item)
    }

    // the albums most of these songs are from: on top, where there is room beside the name
    readonly property var topAlbums: {
        if (root.kind !== "playlist" && root.kind !== "liked") return []
        const seen = {}
        for (const t of root.tracks) { const a = t?.album; if (a?.id && (a.images ?? []).length > 0) { if (seen[a.id]) seen[a.id].n++; else seen[a.id] = { album: a, n: 1, i: Object.keys(seen).length } } }
        return Object.values(seen).filter(x => x.n > 1).sort((a, b) => b.n - a.n || a.i - b.i).slice(0, 6)
    }

    // a song in the list: Spotify gets the playlist it is in, except where the order here is not Spotify's
    readonly property bool ownOrder: EchoPlayer.engine === "soloist" || kind === "liked" || kind === "artist" || sortKey !== "" || filter.length > 0
    function playFrom(i: int): void {
        const t = root.rows[i]; if (!t) return
        if (!root.ownOrder && root.item?.uri) { MusicApi.play(root.item.uri, true, t.uri); return }
        MusicApi.playUris(root.rows.map(x => x.uri), i)
        if (root.kind !== "artist") MusicStore.fromUri = root.fromKey
        MusicStore.fromItem = { kind: root.kind, item: root.info?.name ? Object.assign({}, root.item, root.info) : root.item }
    }

    // ---- "go to the song playing": a pill at the bottom when the playing song is in this list but scrolled away
    readonly property int playingIndex: {
        const u = MusicStore.player?.item?.uri ?? "", n = Playback.player?.trackTitle ?? ""
        if (!u && !n) return -1
        const r = root.rows
        for (let i = 0; i < r.length; i++) if (u ? r[i]?.uri === u : r[i]?.name === n) return i
        return -1
    }
    readonly property bool playingInView: {
        if (root.playingIndex < 0) return true
        list.contentY; list.height; list.count
        const it = list.itemAtIndex(root.playingIndex)
        return !!it && it.y + it.height > list.contentY && it.y < list.contentY + list.height
    }
    // rows: filtered and sorted
    readonly property var rows: {
        let out = tracks.slice()
        const q = filter.trim().toLowerCase()
        if (q.length > 0) out = out.filter(t => (t.name + " " + MusicStore.artistsOf(t) + " " + (t.album?.name ?? "")).toLowerCase().includes(q))
        const k = sortKey, d = dir
        if (k === "title") out.sort((a, b) => d * a.name.localeCompare(b.name))
        else if (k === "artist") out.sort((a, b) => d * MusicStore.artistsOf(a).localeCompare(MusicStore.artistsOf(b)))
        else if (k === "album") out.sort((a, b) => d * (a.album?.name ?? "").localeCompare(b.album?.name ?? ""))
        else if (k === "date") out.sort((a, b) => d * String(a.added_at ?? "").localeCompare(String(b.added_at ?? "")))
        else if (k === "dur") out.sort((a, b) => d * ((a.duration_ms ?? 0) - (b.duration_ms ?? 0)))
        return out
    }

    // ---- the songs
    SongColumns { id: columns; width: root.width; art: root.kind !== "album"; album: root.kind !== "album"; date: root.kind === "playlist" || root.kind === "liked" }
    ListView {
        id: list
        y: root.smallH + 40; width: parent.width; height: parent.height - y
        clip: true; boundsBehavior: Flickable.StopAtBounds; cacheBuffer: 400
        model: root.rows
        header: Item { width: 1; height: root.bigH - root.smallH }
        delegate: SongRow {
            required property var modelData
            required property int index
            track: modelData; cols: columns; number: index + 1
            selected: !!root.sel[index]
            joinUp: selected && !!root.sel[index - 1]; joinDown: selected && !!root.sel[index + 1]
            draggable: true
            onPlay: root.playFrom(index)
            onPick: root.pickRow(index, false)
            onToggled: { root.toggleSel(index); root.cursor = index }
            onRanged: { root.rangeSel(index); root.cursor = index }
            onAsked: p => root.menuFor(index, p)
            onDragStarted: root.startDrag(index)
            onDragMoved: p => root.moveDrag(p)
            onDragEnded: root.endDrag()
        }
        footer: Column {
            width: root.width; bottomPadding: 32
            Skeleton { visible: !root.loaded && root.slow && root.tracks.length === 0; width: parent.width }
            Label { visible: root.loaded && root.rows.length === 0; x: 80; width: parent.width - 112; height: 44; color: OrbitStyle.sub
                text: root.filter !== "" ? "No song here has “" + root.filter + "” in it" : MusicApi.limited ? "Spotify pauses Orbit for " + MusicApi.limitLeft + ". The songs load after that." : root.kind === "liked" ? "Songs you like are kept here. B likes the one that is playing." : root.mineList ? "This playlist is empty. Drag songs onto it in the sidebar, or press A on a song." : "There are no songs here" }
            Item { visible: more.visible; width: 1; height: 32 }
            Albums { id: more; x: 32; width: parent.width - 64; whole: root.isArtist
                model: root.isArtist ? root.albums : root.others
                title: root.isArtist ? "Albums" : "More by " + ((root.info ?? root.item)?.artists?.[0]?.name ?? "") }
        }
    }
    // an album: a few others by the same artist (one request, kept like the rest)
    property var others: []
    onInfoChanged: {
        const a = root.kind === "album" ? root.info?.artists?.[0] : null
        if (!a?.id || root.others.length > 0) return
        MusicApi.call("GET", "/artists/" + a.id + "/albums?include_groups=album,single,compilation&limit=10&offset=0", null, (s, j) => { if (root && s === 200) root.others = (j?.items ?? []).filter(x => x?.id && x.id !== root.item?.id && x.name !== root.titleText).slice(0, 6) })
    }

    // ---- the names of the columns, under the top
    SongHeader { y: root.headH + 8; width: parent.width; cols: columns; sorts: !root.isArtist; sortKey: root.sortKey; dir: root.dir
        onSort: k => { if (root.sortKey === k) { if (root.dir > 0) root.dir = -1; else { root.sortKey = ""; root.dir = 1 } } else { root.sortKey = k; root.dir = 1 } } }

    // ---- the top
    Item {
        id: head
        width: parent.width; height: root.headH; clip: true
        readonly property var whole: root.info?.name ? Object.assign({}, root.item, root.info) : root.item
        WheelHandler { onWheel: e => list.contentY = Math.max(list.originY, Math.min(list.contentY - e.angleDelta.y, list.originY + Math.max(0, list.contentHeight - list.height))) }
        // big: slides away as you scroll
        Item {
            visible: !root.small; y: -root.scrolled; width: parent.width; height: root.bigH
            Cover {
                id: cover
                x: 32; y: 64; size: 208; round: root.isArtist; icon: root.kind === "liked" ? "favorite" : root.isArtist ? "person" : "music_note"; url: root.art
                Rectangle { visible: root.mine && ch.hovered; anchors.fill: parent; color: Qt.rgba(0, 0, 0, 0.6)
                    Label { anchors.fill: parent; horizontalAlignment: Text.AlignHCenter; text: "Edit details"; color: "#ffffff" } }
                Hit { id: ch; anchors.fill: parent; enabled: root.mine; onTapped: MusicStore.editList = root.info ?? root.item }
            }
            Label { id: name; x: 268; y: 92; width: Math.min(implicitWidth, parent.width - 300); height: 60; size: root.titleText.length > 36 || parent.width < 900 ? 32 : 48; text: root.titleText
                Hit { anchors.fill: parent; enabled: root.mine; onTapped: MusicStore.editList = root.info ?? root.item } }
            Label { id: sub; x: 268; y: 156; width: parent.width - 300; height: 28; text: root.subText; color: OrbitStyle.sub }
            Item {
                id: tops
                readonly property real from: 268 + Math.max(name.width, Math.min(sub.implicitWidth, 520), actions.width + 8 + find.width) + 56
                readonly property int fits: Math.min(root.topAlbums.length, Math.floor((parent.width - 32 - from + 20) / 140))
                visible: fits > 1; x: parent.width - 32 - width; y: 60; width: fits * 140 - 20; height: 208
                Label { height: 20; size: 14; text: "Most songs are from"; color: OrbitStyle.sub }
                Repeater { model: tops.visible ? root.topAlbums.slice(0, tops.fits) : []
                    CoverTile { required property var modelData; required property int index; x: index * 140; y: 28; width: 120; kind: "album"; item: modelData.album; sub: root.count(modelData.n, "song", "songs") } }
            }
            Row {
                id: actions
                x: 268; y: 208; height: 48; spacing: 8
                PushButton { main: true; height: 48; icon: root.nowPlayingHere ? "pause" : "play_arrow"; text: root.nowPlayingHere ? "Pause" : "Play"; onTapped: root.playAll() }
                Item { width: 4; height: 1 }
                IconButton { visible: !root.isArtist; anchors.verticalCenter: parent.verticalCenter; icon: "shuffle"; size: 24; tip: "Shuffle play"
                    onTapped: { if (root.kind !== "liked") { MusicStore.shufflePlus(root.item); return }
                        if (!MusicStore.shuffle) MusicStore.setShuffleOn(true); if (root.rows.length > 0) root.playFrom(Math.floor(Math.random() * root.rows.length)) } }
                IconButton { visible: root.kind !== "liked"; anchors.verticalCenter: parent.verticalCenter; readonly property bool pinned: MusicStore.isPinned(root.item?.id ?? ""); icon: "push_pin"; size: 24; on: pinned; fill: pinned ? 1 : 0; tip: pinned ? "Unpin" : "Pin to the top of the sidebar"; onTapped: MusicStore.togglePin(root.item.id) }
                IconButton { visible: root.kind !== "liked"; anchors.verticalCenter: parent.verticalCenter; readonly property bool done: MusicStore.copiedId !== "" && MusicStore.copiedId === (root.item?.id ?? ""); icon: done ? "check" : "share"; size: 24; on: done; tip: "Copy the link"; onTapped: MusicStore.share(root.kind, root.item?.id ?? "") }
                IconButton { id: dots; visible: root.kind !== "liked"; anchors.verticalCenter: parent.verticalCenter; icon: "more_horiz"; size: 24; tip: "More"; onTapped: { const p = dots.mapToItem(null, 0, 44); MusicStore.openListMenu(root.kind, head.whole, p.x, p.y) } }
            }
        }
        // small: one line
        Row {
            visible: root.small; x: 116; anchors.verticalCenter: parent.verticalCenter; spacing: 12
            Cover { size: 44; round: root.isArtist; url: root.art; icon: cover.icon }
            Label { width: Math.min(implicitWidth, Math.max(80, find.x - 116 - 44 - 24 - 140)); height: 40; size: 20; text: root.titleText }
            PushButton { main: true; icon: root.nowPlayingHere ? "pause" : "play_arrow"; text: root.nowPlayingHere ? "Pause" : "Play"; onTapped: root.playAll() }
        }
        // find a song in this list
        Item {
            id: find
            readonly property alias input: field.input
            readonly property bool open: field.input.activeFocus || root.filter !== ""
            visible: !root.isArtist
            x: root.small ? parent.width - width - (root.underButtons ? 192 : 104) : actions.x + actions.width + 8       // big: after the other buttons
            y: root.small ? 12 : 210 - root.scrolled; width: open ? 280 : 40; height: 44
            Field { id: field; opacity: find.open ? 1 : 0; width: 280; icon: "search"; clearable: true; hint: "Find in this list"; onTextChanged: root.filter = text }
            IconButton { visible: !find.open; anchors.verticalCenter: parent.verticalCenter; icon: "search"; size: 24; tip: "Find in this list"; onTapped: field.input.forceActiveFocus() }
        }
    }

    // ---- the playing song is in this list, but scrolled away
    Popup {
        z: 20; visible: !root.playingInView && root.playingIndex >= 0 && root.selCount < 2
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 16 }
        width: go.width; height: go.height; radius: 7
        PushButton { id: go; icon: "my_location"; text: "Go to the song playing"; onTapped: list.positionViewAtIndex(root.playingIndex, ListView.Center) }
    }

    // ---- what follows the pointer while you drag songs: their name, or how many
    Popup {
        id: ghost
        parent: root.Window.window ? root.Window.window.contentItem : root
        z: 1000
        visible: MusicStore.dragging && MusicStore.dragTracks.length > 0
        x: root.dragPos.x + 14; y: root.dragPos.y + 10
        width: Math.min(360, held.implicitWidth + 24); height: 40; radius: 7
        Drag.active: visible
        Drag.keys: ["orbit-tracks"]
        Drag.hotSpot.x: -14; Drag.hotSpot.y: -10
        Label { id: held; x: 12; width: parent.width - 24; height: 40; color: ghost.Drag.target ? OrbitStyle.accent : OrbitStyle.text
            text: MusicStore.dragTracks.length === 1 ? (MusicStore.dragTracks[0]?.name ?? "") : MusicStore.dragTracks.length + " songs" }
    }
    // ---- where a dragged song would land in your playlist
    Rectangle {
        z: 11; visible: root.dropAt >= 0 && MusicStore.dragging
        x: 24; width: root.width - 48; height: 2; radius: 1; color: OrbitStyle.accent
        y: {
            void list.contentY
            const n = root.rows.length
            if (root.dropAt < 0 || n === 0) return 0
            const it = list.itemAtIndex(Math.min(root.dropAt, n - 1))
            return it ? list.y + it.y - list.contentY + (root.dropAt >= n ? it.height : 0) - 1 : 0
        }
    }

    // ---- what to do with the picked songs
    Popup {
        z: 21; visible: root.selCount > 1 && !MusicStore.dragging
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 16 }
        width: acts.width + 16; height: 56; radius: 12
        Row {
            id: acts
            x: 8; anchors.verticalCenter: parent.verticalCenter; spacing: 6
            Label { height: 40; leftPadding: 8; rightPadding: 8; text: root.selCount + " songs"; elide: Text.ElideNone }
            PushButton { icon: "queue_music"; text: "Add to queue"; onTapped: root.queuePicked() }
            PushButton { icon: "add_circle"; text: "Add to a playlist"; onTapped: root.addPicked() }
            PushButton { visible: root.mineList; icon: "remove_circle"; text: "Remove"; onTapped: root.removePicked() }
            IconButton { icon: "close"; tip: "Pick none"; onTapped: root.clearSel() }
        }
    }
}
