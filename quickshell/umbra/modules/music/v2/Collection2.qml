import QtQuick
import Quickshell.Widgets
import qs.modules.music.orbit
import qs.modules.music

// A playlist, an album, an artist or Liked Songs, one page for all four. A tinted header with a big sharp cover, a
// row of actions, the song list (only the rows on screen exist), and for artists the albums underneath. When you scroll
// past the header a slim bar keeps Play and the name on top.
ListView {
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
    readonly property real dpr: Screen.devicePixelRatio
    readonly property string uri: kind === "liked" ? "" : (item?.uri ?? "")
    readonly property bool isArtist: kind === "artist"

    clip: true
    boundsBehavior: Flickable.StopAtBounds
    cacheBuffer: 600
    footerPositioning: ListView.InlineFooter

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
    Timer { id: reloadSoon; interval: 700; onTriggered: MusicApi.playlistItems(root.item?.id, t => { if (root) root.tracks = t }, t => { if (root) root.tracks = t }) }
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
        const lp = root.mapFromItem(null, p.x, p.y)
        if (lp.x < 0 || lp.x > root.width || lp.y < 0 || lp.y > root.height) { root.dropAt = -1; return }
        let i = root.indexAt(lp.x, lp.y + root.contentY)
        if (i < 0) { root.dropAt = lp.y + root.contentY > root.contentHeight + root.originY - 120 ? root.rows.length : -1; return }
        const it = root.itemAtIndex(i)
        if (it && (lp.y + root.contentY) > it.y + it.height / 2) i++
        root.dropAt = i
        // near the top or bottom edge: keep scrolling
        scroller.dir = lp.y < 60 ? -1 : (lp.y > root.height - 60 ? 1 : 0)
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
        root.tracks = arr
        MusicApi.moveInPlaylist(root.item.id, from, before, ok => { if (!ok) { root.tracks = old; MusicStore.tell("Couldn't move it") } })
    }
    Timer { id: scroller; property int dir: 0; interval: 30; repeat: true; running: dir !== 0 && MusicStore.dragging
        onTriggered: { root.contentY = Math.max(root.originY, Math.min(root.contentY + dir * 14, root.contentHeight + root.originY - root.height)); root.moveDrag(root.dragPos) } }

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
            MusicApi.playlistItems(item?.id, t => { if (root) root.tracks = t }, t => { if (root) root.tracks = t })
        } else if (kind === "album") {
            MusicApi.album(item.id, (j, t) => { if (!root) return; root.info = j; root.tracks = t })
        } else if (kind === "liked") {
            MusicApi.liked((t, n) => { if (!root) return; root.tracks = t; root.total = n })     // (fills in page by page)
        } else if (kind === "artist") {
            MusicApi.artist(item.id, j => { if (root) root.info = j })
            MusicApi.artistTop(item.id, t => {
                if (!root) return
                if (t) root.tracks = t
                else MusicApi.search("artist:\"" + item.name + "\"", r => { if (root) root.tracks = (r?.tracks?.items ?? []).filter(x => x).slice(0, 8) })
            })
            MusicApi.artistAlbums(item.id, a => { if (root) root.albums = a })
        }
    }

    readonly property string art: kind === "liked" ? "" : MusicStore.artOf(info ?? item, true)
    readonly property string titleText: kind === "liked" ? "Liked Songs" : (item?.name ?? "")
    readonly property string kindText: kind === "liked" ? "Playlist" : (kind === "album" ? (info?.album_type === "single" ? "Single" : "Album") : (kind === "artist" ? "Artist" : "Playlist"))
    readonly property string subText: {
        if (kind === "liked") return total > 0 ? total + " songs" : ""
        if (kind === "playlist") return (info?.owner?.display_name ?? item?.owner?.display_name ?? "") + (tracks.length > 0 ? " · " + tracks.length + " songs" : "")
        if (kind === "album") return MusicStore.artistsOf(info ?? item) + " · " + (info?.release_date ?? item?.release_date ?? "").slice(0, 4) + (tracks.length > 0 ? " · " + tracks.length + " songs" : "")
        return info?.followers ? Number(info.followers.total).toLocaleString(Qt.locale(), "f", 0) + " followers" : ""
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

    // rows: filtered and sorted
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
        root.contentY; root.height; root.count
        const it = root.itemAtIndex(root.playingIndex)
        return !!it && it.y + it.height > root.contentY + 60 && it.y < root.contentY + root.height - 60
    }
    Rectangle {
        parent: root
        z: 30
        visible: opacity > 0
        opacity: !root.playingInView && root.playingIndex >= 0 ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 140 } }
        // (centred on the window, the same line as the play button and the search box, kept inside the list)
        readonly property real winMid: { root.width; root.x; const w = root.Window.window; return w ? root.mapFromItem(null, w.width / 2, 0).x : root.width / 2 }
        x: Math.max(12, Math.min(root.width - width - 12, Math.round(winMid - width / 2)))
        anchors.bottom: parent.bottom; anchors.bottomMargin: 20
        width: goRow.implicitWidth + 24; height: 32; radius: 8
        color: goH.hovered ? "#FFFFFF" : "#E8E8E8"
        Row { id: goRow; anchors.centerIn: parent; spacing: 6
            OrbitIcon { anchors.verticalCenter: parent.verticalCenter; name: "graphic_eq"; size: 18; color: "#121212" }
            OText { anchors.verticalCenter: parent.verticalCenter; height: 20; text: "Now playing"; font.pixelSize: 13; font.weight: Font.DemiBold; color: "#121212"; elide: Text.ElideNone } }
        Hit { id: goH; anchors.fill: parent; onTapped: root.positionViewAtIndex(root.playingIndex, ListView.Center) }
    }
    readonly property var rows: {
        let out = tracks.slice()
        const q = filter.trim().toLowerCase()
        if (q.length > 0) out = out.filter(t => (t.name + " " + MusicStore.artistsOf(t) + " " + (t.album?.name ?? "")).toLowerCase().includes(q))
        const k = sortKey, d = dir
        if (k === "title") out.sort((a, b) => d * a.name.localeCompare(b.name))
        else if (k === "album") out.sort((a, b) => d * (a.album?.name ?? "").localeCompare(b.album?.name ?? ""))
        else if (k === "date") out.sort((a, b) => d * String(a.added_at ?? "").localeCompare(String(b.added_at ?? "")))
        else if (k === "dur") out.sort((a, b) => d * ((a.duration_ms ?? 0) - (b.duration_ms ?? 0)))
        return out
    }
    model: rows

    // columns, shared by the header row and every song
    readonly property bool showAlbum: !isArtist && kind !== "album"
    readonly property bool showDate: kind === "playlist" || kind === "liked"
    readonly property real avail: Math.max(240, width - 80 - 224)     // (right of it: the hover buttons and the length)
    readonly property real titleW: showAlbum && showDate ? (avail - 32) * 0.44 : (showAlbum ? (avail - 16) * 0.6 : avail)
    readonly property real albumW: showAlbum && showDate ? (avail - 32) * 0.30 : (showAlbum ? (avail - 16) * 0.4 : 0)
    readonly property real dateW: showAlbum && showDate ? (avail - 32) * 0.26 : 0
    readonly property real albumX: 80 + titleW + 16
    readonly property real dateX: albumX + albumW + 16

    delegate: TrackRow2 {
        required property var modelData
        required property int index
        track: modelData; number: index + 1; context: root.kind === "artist" ? null : (root.kind === "liked" ? null : root.item)
        showAlbum: root.showAlbum; showDate: root.showDate; showArt: root.isArtist
        titleX: 80; titleW: root.titleW; albumX: root.albumX; albumW: root.albumW; dateX: root.dateX; dateW: root.dateW
        // Soloist plays one song at a time and has no "play this playlist" call, so a click hands it the list from this song down
        custom: EchoPlayer.engine === "soloist" || root.kind === "liked" || root.kind === "artist" || root.sortKey !== "" || root.filter.length > 0
        onChosen: { MusicApi.playUris(root.rows.map(t => t.uri), index); if (root.kind !== "artist") MusicStore.fromUri = root.fromKey; MusicStore.fromItem = { kind: root.kind, item: root.info?.name ? Object.assign({}, root.item, root.info) : root.item } }
        selected: !!root.sel[index]
        draggable: true
        onToggled: root.toggleSel(index)
        onRanged: root.rangeSel(index)
        onDragStarted: root.startDrag(index)
        onDragMoved: p => root.moveDrag(p)
        onDragEnded: root.endDrag()
    }

    // ---- the top: tinted header, actions, column titles
    header: Item {
        width: root.width; height: 248 + 72 + (root.isArtist ? 48 : 40)

        // a soft wash of the cover's colour that fades into the glass
        Image { x: 0; y: 0; width: parent.width; height: 248; source: CoverCache.src(root.art); sourceSize: Qt.size(16, 16); fillMode: Image.PreserveAspectCrop; smooth: true; cache: true; asynchronous: true; opacity: 0.5 }
        Rectangle { x: 0; y: 0; width: parent.width; height: 248; gradient: Gradient { GradientStop { position: 0; color: "#00000000" } GradientStop { position: 1; color: "#40000000" } } }
        Image { x: 0; y: 248; width: parent.width; height: 72; source: CoverCache.src(root.art); sourceSize: Qt.size(16, 16); fillMode: Image.PreserveAspectCrop; smooth: true; cache: true; asynchronous: true; opacity: 0.18 }

        ClippingRectangle {
            x: 32; y: 32; width: 192; height: 192; radius: root.isArtist ? 96 : 16; color: Qt.rgba(1, 1, 1, 0.10)
            border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.16)
            // Liked Songs: Spotify's purple-to-blue tile, like everywhere else in Orbit
            Rectangle { visible: root.kind === "liked"; anchors.fill: parent
                gradient: Gradient { orientation: Gradient.Horizontal; GradientStop { position: 0; color: "#450AF5" } GradientStop { position: 1; color: "#8E8EE5" } } }
            OrbitIcon { visible: root.art.length === 0; anchors.centerIn: parent; name: root.kind === "liked" ? "favorite" : "music_note"; fill: 1; size: 72; color: "#F2F2F2" }
            Image { anchors.fill: parent; source: CoverCache.src(root.art); sourceSize: Qt.size(Math.ceil(192 * root.dpr), Math.ceil(192 * root.dpr)); fillMode: Image.PreserveAspectCrop; asynchronous: true; smooth: true; mipmap: true; cache: true }
        }
        Rectangle {
            visible: root.mine; x: 32; y: 32; width: 192; height: 192; radius: 16; color: "#99000000"
            opacity: coverHov.hovered ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 100 } }
            Column { anchors.centerIn: parent; spacing: 6
                OrbitIcon { anchors.horizontalCenter: parent.horizontalCenter; name: "edit"; size: 40; color: "#FFFFFF" }
                OText { anchors.horizontalCenter: parent.horizontalCenter; text: "Choose photo"; font.pixelSize: 14; elide: Text.ElideNone } }
            HoverHandler { id: coverHov; cursorShape: Qt.PointingHandCursor }
            TapHandler { onTapped: MusicStore.editList = root.info ?? root.item }
        }
        Column {
            x: 248; y: 32; width: parent.width - 248 - 32; height: 192; spacing: 4
            Item { width: 1; height: 192 - hero.height - 8 }
            Column {
                id: hero
                width: parent.width; spacing: 4
                OText { height: 16; text: root.kindText.toUpperCase(); font.pixelSize: 11; font.letterSpacing: 1.2; color: Qt.rgba(1, 1, 1, 0.6) }
                OText { width: Math.min(parent.width, implicitWidth); height: 56; text: root.titleText;
                    HoverHandler { enabled: root.mine; cursorShape: Qt.PointingHandCursor }
                    TapHandler { enabled: root.mine; onTapped: MusicStore.editList = root.info ?? root.item } font.pixelSize: root.titleText.length > 28 ? 36 : 48; font.weight: Font.Black; font.letterSpacing: -1 }
                OText { width: parent.width; height: 24; text: root.subText; font.pixelSize: 14; font.weight: Font.Medium; color: Qt.rgba(1, 1, 1, 0.65) }
            }
        }

        // actions
        Item {
            y: 248; width: parent.width; height: 72
            Row {
                x: 32; anchors.verticalCenter: parent.verticalCenter; spacing: 12
                Rectangle {
                    width: 56; height: 56; radius: 28; color: pp.pressed ? "#1AB54F" : (pph.hovered ? "#3BE477" : "#1ED760")
                    scale: pp.pressed ? 0.96 : (pph.hovered ? 1.04 : 1)
                    Behavior on scale { NumberAnimation { duration: 90 } }
                    OrbitIcon { anchors.centerIn: parent; name: root.nowPlayingHere ? "pause" : "play_arrow"; fill: 1; size: 32; color: "#000000" }
                    HoverHandler { id: pph; cursorShape: Qt.PointingHandCursor }
                    TapHandler { id: pp; onTapped: root.playAll() }
                }
                Rectangle {
                    visible: root.kind === "playlist"; width: 48; height: 48; radius: 24; anchors.verticalCenter: parent.verticalCenter
                    color: "transparent"
                    scale: 1
                    OrbitIcon { anchors.centerIn: parent; name: "shuffle"; size: 30; color: shh.hovered ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.72) }
                    HoverHandler { id: shh; cursorShape: Qt.PointingHandCursor; onHoveredChanged: hovered ? MusicStore.showTip(shh, "Shuffle play") : MusicStore.hideTip(shh) }
                    TapHandler { onTapped: MusicStore.shufflePlus(root.item) }
                }
                Rectangle {
                    visible: root.kind === "playlist" || root.kind === "album" || root.kind === "artist"; width: 48; height: 48; radius: 24; anchors.verticalCenter: parent.verticalCenter
                    readonly property bool on: MusicStore.isPinned(root.item?.id ?? "")
                    color: "transparent"
                    scale: 1
                    OrbitIcon { anchors.centerIn: parent; name: "push_pin"; fill: parent.on ? 1 : 0; size: 28; color: parent.on ? "#1ED760" : (pnh.hovered ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.72)) }
                    HoverHandler { id: pnh; cursorShape: Qt.PointingHandCursor; onHoveredChanged: hovered ? MusicStore.showTip(pnh, parent.on ? "Unpin" : "Pin to the top of Your Library") : MusicStore.hideTip(pnh) }
                    TapHandler { onTapped: MusicStore.togglePin(root.item.id) }
                }
                // share: copies the link (the icon turns into a tick for a moment)
                Rectangle {
                    visible: root.kind === "playlist" || root.kind === "album" || root.kind === "artist"; width: 48; height: 48; radius: 24; anchors.verticalCenter: parent.verticalCenter
                    readonly property bool done: MusicStore.copiedId !== "" && MusicStore.copiedId === (root.item?.id ?? "")
                    color: "transparent"; scale: 1
                    OrbitIcon { anchors.centerIn: parent; name: parent.done ? "check" : "share"; size: 26; color: parent.done ? "#1ED760" : (shrh.hovered ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.72)) }
                    Hit { id: shrh; anchors.fill: parent; tip: "Copy link to share"; onTapped: MusicStore.share(root.kind, root.item?.id ?? "") }
                }
                // ⋯: the same menu as a right-click in Your Library (shuffle play, add to queue, copy link...)
                Rectangle {
                    visible: root.kind === "playlist" || root.kind === "album" || root.kind === "artist"; width: 48; height: 48; radius: 24; anchors.verticalCenter: parent.verticalCenter
                    color: "transparent"; scale: 1
                    OrbitIcon { anchors.centerIn: parent; name: "more_horiz"; size: 30; color: mrh.hovered ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.72) }
                    Hit { id: mrh; anchors.fill: parent; tip: "More options"
                        onTapped: { const p = parent.mapToItem(null, 0, parent.height + 4); MusicStore.openListMenu(root.kind, root.info?.name ? Object.assign({}, root.item, root.info) : root.item, p.x, p.y) } }
                }
            }
            // filter this list
            Rectangle {
                visible: !root.isArtist
                anchors { right: parent.right; rightMargin: 32; verticalCenter: parent.verticalCenter }
                width: fbox.activeFocus || root.filter.length > 0 ? 260 : 44; height: 40; radius: 20
                readonly property bool opened: fbox.activeFocus || root.filter.length > 0
                color: opened ? Qt.rgba(1, 1, 1, 0.10) : "transparent"; border.width: 0
                Behavior on width { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                OrbitIcon { x: 11; anchors.verticalCenter: parent.verticalCenter; name: "search"; size: 24; color: parent.opened ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.72) }
                TextInput { id: fbox; x: 40; width: parent.width - 52; anchors.verticalCenter: parent.verticalCenter; color: "#F2F2F2"; font.family: "Inter"; font.hintingPreference: Font.PreferNoHinting; font.pixelSize: 13; clip: true; selectByMouse: true
                    text: root.filter; onTextChanged: root.filter = text; Keys.onEscapePressed: { text = ""; focus = false } }
                OText { x: 40; height: 40; visible: fbox.text.length === 0 && parent.width > 100; text: "Filter this list"; font.pixelSize: 13; color: Qt.rgba(1, 1, 1, 0.45) }
                TapHandler { onTapped: fbox.forceActiveFocus() }
            }
        }

        // column titles (click one to sort)
        Item {
            y: 248 + 72; width: parent.width; height: root.isArtist ? 48 : 40
            OText { visible: root.isArtist; x: 32; y: 8; height: 32; text: "Popular"; font.pixelSize: 20; font.weight: Font.DemiBold }
            Item {
                visible: !root.isArtist; width: parent.width; height: 40
                component Col: Item {
                    id: col
                    property string label
                    property string key
                    height: 40
                    readonly property bool on: root.sortKey === key
                    OText { anchors.verticalCenter: parent.verticalCenter; width: parent.width - 20; height: 16; text: col.label; font.pixelSize: 11; font.letterSpacing: 1.2; color: col.on ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.5) }
                    OrbitIcon { visible: col.on; anchors { right: parent.right; verticalCenter: parent.verticalCenter } name: root.dir > 0 ? "arrow_upward" : "arrow_downward"; size: 14; color: "#FFFFFF" }
                    TapHandler { onTapped: { if (root.sortKey === col.key) { if (root.dir > 0) root.dir = -1; else { root.sortKey = ""; root.dir = 1 } } else { root.sortKey = col.key; root.dir = 1 } } }
                }
                OText { x: 32; width: 40; height: 40; horizontalAlignment: Text.AlignHCenter; text: "#"; font.family: OrbitStyle.mono; font.pixelSize: 12; font.weight: Font.Normal; color: Qt.rgba(1, 1, 1, 0.5) }
                Col { x: 80; width: root.titleW; label: "TITLE"; key: "title" }
                Col { visible: root.showAlbum; x: root.albumX; width: root.albumW; label: "ALBUM"; key: "album" }
                Col { visible: root.showDate; x: root.dateX; width: root.dateW; label: "DATE ADDED"; key: "date" }
                Col { x: parent.width - 40 - 56; width: 56; label: "TIME"; key: "dur" }
            }
            Rectangle { visible: !root.isArtist; x: 32; y: 39; width: parent.width - 64; height: 1; color: Qt.rgba(1, 1, 1, 0.12) }
        }
    }

    // ---- the bottom: for an artist, their albums
    footer: Item {
        width: root.width; height: skel.height + (root.isArtist && root.albums.length > 0 ? disco.height + 64 : 48)
        // placeholder rows while loading, laid out like real ones and breathing softly
        Column {
            id: skel
            width: parent.width; height: !root.loaded && root.slow && root.tracks.length === 0 ? implicitHeight : 0; visible: height > 0
            Repeater {
                model: 8
                delegate: Item {
                    id: sk
                    required property int index
                    width: skel.width; height: 56
                    opacity: 1 - sk.index * 0.09
                    readonly property real w1: 0.45 + ((sk.index * 37) % 40) / 100
                    Rectangle { visible: !root.isArtist; x: 44; anchors.verticalCenter: parent.verticalCenter; width: 14; height: 10; radius: 3; color: Qt.rgba(1, 1, 1, pulse.v) }
                    Rectangle { visible: root.isArtist; x: 32; anchors.verticalCenter: parent.verticalCenter; width: 40; height: 40; radius: 4; color: Qt.rgba(1, 1, 1, pulse.v) }
                    Rectangle { x: 80; y: 12; width: root.titleW * sk.w1; height: 12; radius: 4; color: Qt.rgba(1, 1, 1, pulse.v * 1.2) }
                    Rectangle { x: 80; y: 32; width: root.titleW * sk.w1 * 0.55; height: 10; radius: 4; color: Qt.rgba(1, 1, 1, pulse.v * 0.8) }
                    Rectangle { visible: root.showAlbum; x: root.albumX; anchors.verticalCenter: parent.verticalCenter; width: root.albumW * 0.5; height: 10; radius: 4; color: Qt.rgba(1, 1, 1, pulse.v * 0.8) }
                    Rectangle { anchors { right: parent.right; rightMargin: 40; verticalCenter: parent.verticalCenter } width: 32; height: 10; radius: 4; color: Qt.rgba(1, 1, 1, pulse.v * 0.8) }
                }
            }
            QtObject { id: pulse; property real v: 0.06
                SequentialAnimation on v { running: skel.visible; loops: Animation.Infinite
                    NumberAnimation { to: 0.11; duration: 700; easing.type: Easing.InOutSine }
                    NumberAnimation { to: 0.06; duration: 700; easing.type: Easing.InOutSine } } }
        }
        Discography { id: disco; visible: root.isArtist && root.albums.length > 0; x: 32; y: skel.height + 32; width: parent.width - 64; model: root.albums }
    }

    // ---- the slim bar that stays on top once the header has scrolled away
    // (tinted with the cover's colour, like Spotify's, and it fades in instead of popping)
    Rectangle {
        parent: root.parent
        readonly property bool on: root.contentY - root.originY > 220
        visible: opacity > 0.01; opacity: on ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 140; easing.type: Easing.OutQuad } }
        x: root.x; y: root.y; width: root.width; height: 64; z: 10
        color: "#141418"; clip: true
        Image { anchors.fill: parent; source: CoverCache.src(root.art); sourceSize: Qt.size(16, 16); fillMode: Image.PreserveAspectCrop; smooth: true; cache: true; asynchronous: true; opacity: 0.6 }
        Rectangle { anchors.fill: parent; color: "#59000000" }
        Rectangle { y: 63; width: parent.width; height: 1; color: Qt.rgba(1, 1, 1, 0.10) }
        Rectangle { x: 24; anchors.verticalCenter: parent.verticalCenter; width: 44; height: 44; radius: 22; color: sph.hovered ? "#3BE477" : "#1ED760"
            scale: sph.hovered ? 1.04 : 1
            Behavior on scale { NumberAnimation { duration: 90 } }
            OrbitIcon { anchors.centerIn: parent; name: root.nowPlayingHere ? "pause" : "play_arrow"; fill: 1; size: 26; color: "#000000" }
            HoverHandler { id: sph; cursorShape: Qt.PointingHandCursor }
            TapHandler { onTapped: root.playAll() } }
        OText { x: 84; width: parent.width - 108; height: 64; text: root.titleText; font.pixelSize: 22; font.weight: Font.Bold }
    }

    // ---- what follows the cursor while dragging songs: their name, or how many
    Rectangle {
        id: ghost
        parent: root.Window.window ? root.Window.window.contentItem : root
        z: 1000
        visible: MusicStore.dragging && MusicStore.dragTracks.length > 0
        x: root.dragPos.x + 14; y: root.dragPos.y + 10
        width: gRow.implicitWidth + 28; height: 36; radius: 18
        color: "#F2282830"; border.width: 1; border.color: ghost.Drag.target ? "#1ED760" : Qt.rgba(1, 1, 1, 0.2)
        Drag.active: visible
        Drag.keys: ["orbit-tracks"]
        Drag.hotSpot.x: -14; Drag.hotSpot.y: -10
        Row { id: gRow; anchors.centerIn: parent; spacing: 8
            OrbitIcon { anchors.verticalCenter: parent.verticalCenter; name: "music_note"; size: 18; color: ghost.Drag.target ? "#1ED760" : "#FFFFFF" }
            OText { anchors.verticalCenter: parent.verticalCenter; elide: Text.ElideNone; font.pixelSize: 13
                text: MusicStore.dragTracks.length === 1 ? (MusicStore.dragTracks[0]?.name ?? "") : MusicStore.dragTracks.length + " songs" } }
    }

    // ---- where a dragged song would land in your playlist
    Rectangle {
        parent: root.parent
        z: 11
        visible: root.dropAt >= 0 && MusicStore.dragging
        x: root.x + 24; width: root.width - 48; height: 2; radius: 1; color: "#1ED760"
        y: {
            void root.contentY
            const n = root.rows.length
            if (root.dropAt < 0 || n === 0) return 0
            const it = root.itemAtIndex(Math.min(root.dropAt, n - 1))
            if (!it) return 0
            return root.y + it.y - root.contentY + (root.dropAt >= n ? it.height : 0) - 1
        }
    }

    // ---- what to do with the selected songs
    Rectangle {
        parent: root.parent
        z: 12
        visible: opacity > 0.01; opacity: root.selCount > 0 ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 120 } }
        x: root.x + (root.width - width) / 2; y: root.y + root.height - height - 20 + (root.selCount > 0 ? 0 : 10)
        Behavior on y { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
        width: selRow.implicitWidth + 16; height: 48; radius: 24
        color: "#F7232327"; border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.14)
        Row {
            id: selRow
            anchors.centerIn: parent; spacing: 4
            OText { anchors.verticalCenter: parent.verticalCenter; leftPadding: 12; rightPadding: 8; elide: Text.ElideNone; font.pixelSize: 14; font.weight: Font.DemiBold
                text: root.selCount + (root.selCount === 1 ? " song selected" : " songs selected") }
            component SelBtn: Rectangle {
                id: sb
                property string icon
                property string label
                signal tapped()
                anchors.verticalCenter: parent.verticalCenter
                width: sbRow.implicitWidth + 24; height: 36; radius: 18
                color: sbh.pressed ? Qt.rgba(1, 1, 1, 0.2) : (sbh.hovered ? Qt.rgba(1, 1, 1, 0.12) : "transparent")
                Row { id: sbRow; anchors.centerIn: parent; spacing: 6
                    OrbitIcon { anchors.verticalCenter: parent.verticalCenter; name: sb.icon; size: 20; color: "#FFFFFF" }
                    OText { anchors.verticalCenter: parent.verticalCenter; text: sb.label; font.pixelSize: 13; elide: Text.ElideNone } }
                Hit { id: sbh; anchors.fill: parent; onTapped: sb.tapped() }
            }
            SelBtn { icon: "add_circle"; label: "Add to playlist"
                onTapped: { const t = root.selTracks; MusicStore.pickMany = t; MusicStore.pickTrack = t[0] } }
            SelBtn { icon: "queue_music"; label: "Add to queue"
                onTapped: { const t = root.selTracks; MusicStore.know(t); for (const x of t) MusicApi.queue(x.uri); MusicStore.tell(t.length === 1 ? "Added to the queue" : "Added " + t.length + " songs to the queue"); root.clearSel() } }
            SelBtn { visible: root.mineList; icon: "remove_circle"; label: "Remove"
                onTapped: {
                    const t = root.selTracks, uris = t.map(x => x.uri), old = root.tracks
                    root.tracks = root.tracks.filter(x => !uris.includes(x.uri)); root.clearSel()
                    MusicApi.removeManyFromPlaylist(root.item.id, uris, ok => {
                        if (ok) MusicStore.tellAction("Removed " + (t.length === 1 ? t[0].name : t.length + " songs"), "Undo", () => { MusicApi.addManyToPlaylist(root.item.id, uris, null); root.tracks = old })
                        else { root.tracks = old; MusicStore.tell("Couldn't remove them") }
                    })
                } }
            Item { anchors.verticalCenter: parent.verticalCenter; width: 36; height: 36
                Rectangle { anchors.fill: parent; radius: 18; color: clh.hovered ? Qt.rgba(1, 1, 1, 0.12) : "transparent" }
                OrbitIcon { anchors.centerIn: parent; name: "close"; size: 20; color: "#FFFFFF" }
                Hit { id: clh; anchors.fill: parent; onTapped: root.clearSel() } }
        }
    }
}
