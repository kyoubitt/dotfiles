pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.music.system
import qs.services

// Orbit's state: where you are (with back and forward), what is loaded, what Spotify says is playing, and the
// little things that act on it (heart, trash bin, loop, queue). Nothing here draws.
Singleton {
    id: root

    property bool active: false
    readonly property string home: Quickshell.env("HOME") + "/.local/state/umbra-music"

    // ---- where you are
    property var stack: [{ page: "home", arg: null }]
    property int at: 0
    readonly property string page: root.stack[root.at].page
    readonly property var arg: root.stack[root.at].arg
    readonly property bool canBack: root.at > 0
    readonly property bool canForward: root.at < root.stack.length - 1
    property string query: ""
    // what you searched for before: kept on disk, shown on the Search page as chips
    property var searchHistory: []
    FileView { id: histFile; path: root.home + "/search-history.json"; onLoaded: { try { root.searchHistory = JSON.parse(histFile.text()) } catch (e) {} } }
    Timer { id: histSave; interval: 1600
        onTriggered: {
            const q = root.query.trim()
            if (q.length < 3) return
            root.searchHistory = [q].concat(root.searchHistory.filter(x => x.toLowerCase() !== q.toLowerCase())).slice(0, 8)
            histFile.setText(JSON.stringify(root.searchHistory))
        } }
    onQueryChanged: histSave.restart()
    function clearHistory(): void { root.searchHistory = []; histFile.setText("[]") }
    function forgetSearch(q: string): void { root.searchHistory = root.searchHistory.filter(x => x !== q); histFile.setText(JSON.stringify(root.searchHistory)) }
    function go(page: string, arg: var): void {
        const cur = root.stack[root.at]
        if (cur.page === page && (cur.arg?.id ?? "") === (arg?.id ?? "") && page !== "search") return
        const s = root.stack.slice(0, root.at + 1); s.push({ page: page, arg: arg ?? null })
        root.stack = s.slice(-40); root.at = root.stack.length - 1
    }
    function back(): void { if (root.canBack) root.at-- }
    function forward(): void { if (root.canForward) root.at++ }
    function closeSettings(): void { if (root.canBack) root.back(); else root.go("home", null) }
    property bool immersive: false
    // the panel on the right: "" (closed), queue, lyrics or song
    property string panel: ""
    onPanelChanged: root.saveUi()
    function togglePanel(name: string): void { root.panel = root.panel === name ? "" : name }
    property bool commandOpen: false          // the Ctrl+K box
    property string settingsAt: "account"     // the section of the settings page
    function openSettings(section: string): void { if (section !== "") root.settingsAt = section; root.immersive = false; root.go("settings", null) }
    // A narrow window (half a screen) drops the side panel and shrinks the library to covers; the saved choices stay as they were.
    property bool narrow: false

    // ---- what you have
    property var lists: []
    property var recent: []
    property var savedAlbums: []
    property var followedArtists: []
    property var recentCtx: []                 // context uris, newest first
    // The library column: what to show, how it is sorted, and what you hid.
    property string libTab: "playlist"         // playlist | album | artist
    property bool libCovers: true              // covers two by two, or rows
    property string libSort: "recent"          // recent | az | added (albums only)
    onLibTabChanged: root.saveUi()
    onLibCoversChanged: root.saveUi()
    onLibSortChanged: root.saveUi()
    property bool libOpen: true                // full column, or just the covers
    readonly property bool libShown: libOpen && !narrow
    // What you chose in Orbit is kept between runs
    property bool uiLoaded: false
    FileView { id: uiFile; path: root.home + "/ui.json"
        onLoaded: { try { const j = JSON.parse(uiFile.text()); if (j.libOpen !== undefined) root.libOpen = j.libOpen === true; if (j.panel !== undefined) root.panel = j.panel; if (["playlist", "album", "artist"].includes(j.libTab)) root.libTab = j.libTab; if (j.libCovers !== undefined) root.libCovers = j.libCovers === true; if (["recent", "az", "added"].includes(j.libSort)) root.libSort = j.libSort; if (j.glassMode) root.glassMode = j.glassMode; if (j.coverColours !== undefined) root.coverColours = j.coverColours === true; if (j.lyricsSize !== undefined) root.lyricsSize = j.lyricsSize; if (j.showHidden !== undefined) root.showHidden = j.showHidden === true; if (j.discordId) root.discordId = j.discordId; if (j.suggest !== undefined) root.suggest = j.suggest === true; if (j.autoplay !== undefined) root.autoplay = j.autoplay === true; if (j.shuffle !== undefined) root.wantShuffle = j.shuffle === true; if (j.repeat) root.wantRepeat = j.repeat; if (j.volume !== undefined) root.wantVolume = j.volume } catch (e) {} root.uiLoaded = true }
        onLoadFailed: root.uiLoaded = true }
    Timer { interval: 1500; running: true; onTriggered: root.uiLoaded = true }
    function saveUi(): void { if (root.uiLoaded) uiFile.setText(JSON.stringify({ libOpen: root.libOpen, panel: root.panel, libTab: root.libTab, libCovers: root.libCovers, libSort: root.libSort, glassMode: root.glassMode, coverColours: root.coverColours, lyricsSize: root.lyricsSize, showHidden: root.showHidden, discordId: root.discordId, suggest: root.suggest, autoplay: root.autoplay, shuffle: root.wantShuffle, repeat: root.wantRepeat, volume: root.wantVolume })) }
    // Spotify's own picks, both switched in Settings and in the player's ⋯ menu:
    // suggest: every few songs of a list, a song Spotify picks to go with it (new music, marked ✦)
    // autoplay: at the end of a list, Spotify keeps playing songs like it instead of stopping
    property bool suggest: false
    // Settings > Look and Lyrics
    property string glassMode: "umbra"         // umbra (as Umbra's own glass) | clear | solid
    property bool coverColours: true           // the top of a page takes the colour of its cover
    property int lyricsSize: 1                 // 0 small, 1 medium, 2 large
    readonly property int lyricsPx: [22, 30, 38][lyricsSize] ?? 30             // in the side panel
    readonly property int lyricsBig: [54, 68, 82][lyricsSize] ?? 68            // in full screen
    property string discordId: ""              // kept while the Discord status is switched off
    onGlassModeChanged: root.saveUi()
    onCoverColoursChanged: root.saveUi()
    onLyricsSizeChanged: root.saveUi()
    onShowHiddenChanged: root.saveUi()
    property bool autoplay: true
    onSuggestChanged: saveUi()
    onAutoplayChanged: saveUi()
    readonly property bool suggestedNow: (SoloistPlayer.suggested[root.player?.item?.uri ?? ""] ?? false) === true
    onLibOpenChanged: saveUi()
    property bool showHidden: false
    property var hidden: []
    function isHidden(id: string): bool { return root.hidden.includes(id) }
    function toggleHidden(id: string): void {
        root.hidden = root.isHidden(id) ? root.hidden.filter(x => x !== id) : root.hidden.concat([id])
        hiddenFile.setText(JSON.stringify(root.hidden))
        root.tell(root.isHidden(id) ? "Hidden from your library" : "Back in your library")
    }
    FileView { id: hiddenFile; path: root.home + "/hidden.json"; onLoaded: { try { root.hidden = JSON.parse(hiddenFile.text()) } catch (e) {} } }
    // the tiles at the top of Home: Liked Songs, then where you listened last
    readonly property var quickTiles: {
        const out = [{ kind: "liked", item: { id: "liked", name: "Liked Songs", images: [] } }]
        const pool = []
        for (const l of root.lists) if (l) pool.push({ kind: "playlist", item: l })
        for (const a of root.savedAlbums) pool.push({ kind: "album", item: a })
        for (const a of root.followedArtists) pool.push({ kind: "artist", item: a })
        for (const u of root.recentCtx) { const f = pool.find(x => x.item.uri === u); if (f && out.length < 12 && !root.isHidden(f.item.id)) out.push(f) }
        for (const a of root.recent) if (out.length < 12 && !out.some(x => x.item.id === a.id)) out.push({ kind: "album", item: a })
        for (const l of root.lists) if (l && out.length < 12 && !out.some(x => x.item.id === l.id) && !root.isHidden(l.id)) out.push({ kind: "playlist", item: l })
        return out
    }
    // everything in the sidebar: playlists, albums, artists; pinned first, then by how recently you listened. The song
    // playing now does not jump to the top: that rebuilt the whole list on every song change, which froze the window.
    readonly property var libraryItems: {
        const rank = {}, pins = {}
        root.recentCtx.forEach((u, i) => { if (rank[u] === undefined) rank[u] = i })
        root.pinned.forEach(p => pins[p] = true)
        const at = x => (pins[x.item.id] ? 0 : 1000) + (rank[x.item.uri] ?? 999)
        const group = (kind, list) => (list ?? []).filter(l => l && (root.showHidden || !root.isHidden(l.id))).map((l, i) => ({ kind: kind, item: l, i: i })).sort((a, b) => at(a) - at(b) || a.i - b.i)     // (ties keep Spotify's order: sort() alone may mix them)
        return group("playlist", root.lists).concat(group("album", root.savedAlbums), group("artist", root.followedArtists))
    }
    property var topArtistsList: []
    property var topTracksList: []
    property var topAlbums: []
    property string name: ""
    property var me: null
    // what Spotify is playing from (a playlist, an album, an artist): { type, id, uri, name }
    property var ctx: null
    function resolveContext(): void {
        const c = root.player?.context
        if (!c || !c.uri) { root.ctx = null; return }
        if (root.ctx?.uri === c.uri) return
        const m = c.uri.split(":"); const type = m[1], id = m[2]
        const known = type === "playlist" ? root.lists.find(l => l && l.id === id) : null
        root.ctx = { type: type, id: id, uri: c.uri, name: known?.name ?? "" }
        if (!known && (type === "playlist" || type === "album" || type === "artist")) {
            const path = (type === "playlist" ? "/playlists/" : type === "album" ? "/albums/" : "/artists/") + id
            MusicApi.call("GET", path, null, (s, j) => { if (s === 200 && root.ctx?.uri === c.uri) root.ctx = Object.assign({}, root.ctx, { name: j.name, item: j }) })
        } else if (known) root.ctx = Object.assign({}, root.ctx, { item: known })
    }
    function openContext(): void { if (root.ctx && root.ctx.item) root.go(root.ctx.type, root.ctx.item); else if (root.ctx) root.go(root.ctx.type, { id: root.ctx.id, name: root.ctx.name, uri: root.ctx.uri }) }
    property var pinned: []
    // The library lists are kept on disk and reused for 20 minutes, so opening the window costs no requests at all.
    property bool cacheRead: false
    property bool wantLoad: false
    property double cachedAt: 0
    readonly property bool cacheFresh: Date.now() - root.cachedAt < 20 * 60 * 1000
    FileView {
        id: libFile; path: root.home + "/library.json"
        onLoaded: {
            try {
                const c = JSON.parse(libFile.text())
                root.cachedAt = c.t ?? 0
                root.name = c.name ?? ""; root.me = c.me ?? null
                root.lists = c.lists ?? []; root.savedAlbums = c.savedAlbums ?? []; root.followedArtists = c.followedArtists ?? []
                root.recentCtx = c.recentCtx ?? []; root.recent = c.recent ?? []
                root.topArtistsList = c.topArtistsList ?? []; root.topTracksList = c.topTracksList ?? []; root.topAlbums = c.topAlbums ?? []
            } catch (e) {}
            root.cacheRead = true; if (root.wantLoad) { root.wantLoad = false; root.load() }
        }
        onLoadFailed: { root.cacheRead = true; if (root.wantLoad) { root.wantLoad = false; root.load() } }
    }
    Timer { id: saveLib; interval: 2500
        onTriggered: libFile.setText(JSON.stringify({ t: root.cachedAt, name: root.name, me: root.me, lists: root.lists, savedAlbums: root.savedAlbums,
            followedArtists: root.followedArtists, recentCtx: root.recentCtx, recent: root.recent, topArtistsList: root.topArtistsList,
            topTracksList: root.topTracksList, topAlbums: root.topAlbums })) }
    function stash(): void { root.cachedAt = Date.now(); saveLib.restart() }
    function load(force: bool): void {
        if (!MusicApi.signedIn) return
        if (!root.cacheRead) { root.wantLoad = true; return }
        if (!MusicApi.limited && (force === true || !root.cacheFresh)) {
            // the three that fill the sidebar first; the rest a little later, so a restart is never a burst of requests
            MusicApi.playlists(r => { if (r.length > 0) { root.lists = r; root.stash() } })
            MusicApi.savedAlbums(r => { if (r.length > 0) { root.savedAlbums = r; root.stash() } })
            MusicApi.followedArtists(r => { if (r.length > 0) { root.followedArtists = r; root.stash() } })
            lateLoad.restart()
        }
        root.refreshPlayer(); PlayLog.pull()
    }
    Timer { id: lateLoad; interval: 6000
        onTriggered: {
            if (MusicApi.limited) return
            MusicApi.call("GET", "/me", null, (s, j) => { if (s === 200) { root.name = j.display_name ?? ""; root.me = j; root.stash() } })
            MusicApi.recentContexts(r => { if (r.length > 0) { root.recentCtx = r; root.stash() } })
            MusicApi.recent(r => {
                const seen = {}; const out = []
                for (const t of r) if (t?.album && !seen[t.album.id]) { seen[t.album.id] = true; out.push(t.album) }
                if (out.length > 0) { root.recent = out; root.stash() }
            })
            MusicApi.topArtists("short_term", r => { if (r.length > 0) { root.topArtistsList = r.slice(0, 20); root.stash() } })
            MusicApi.topTracks("short_term", r => {
                if (r.length === 0) return
                r = r.slice(0, 20); root.topTracksList = r
                const seen = {}; const out = []
                for (const t of r) if (t.album && !seen[t.album.id]) { seen[t.album.id] = true; out.push(t.album) }
                root.topAlbums = out; root.stash()
            })
        }
    }
    // a new job in make-playlist.json is picked up while Orbit runs (Orbit's own writes to it change nothing)
    FileView { path: root.importPath; watchChanges: true
        onFileChanged: { if (!root.imp && !root.pruning) impWake.restart() } }
    Timer { id: impWake; interval: 3000; onTriggered: { if (!root.imp && !root.pruning && MusicApi.signedIn) root.tryImport() } }
    Connections { target: MusicApi; function onSignedInChanged() { if (MusicApi.signedIn && root.active) root.load() } }
    function isPinned(id: string): bool { return root.pinned.includes(id) }
    function togglePin(id: string): void {
        root.pinned = root.isPinned(id) ? root.pinned.filter(x => x !== id) : root.pinned.concat([id])
        pinFile.setText(JSON.stringify(root.pinned))
    }
    FileView { id: pinFile; path: root.home + "/pins.json"; onLoaded: { try { root.pinned = JSON.parse(pinFile.text()) } catch (e) {} } }

    // ---- what Spotify says is playing (polled only while the window is open)
    property var player: null
    readonly property string itemId: root.player?.item?.id ?? ""
    readonly property bool shuffle: root.player?.shuffle_state ?? false
    readonly property string repeat: root.player?.repeat_state ?? "off"
    property int volume: root.player?.device?.volume_percent ?? 50
    readonly property string deviceName: root.player?.device?.name ?? ""
    property bool liked: false
    property string likedFor: ""             // the song whose heart was last looked up
    // the heart of the playing song: known ones show at once, unknown ones are asked once the song has stayed for a
    // moment (skipping through ten songs used to send ten requests), and a late answer for an old song is dropped
    function askLiked(): void {
        if (root.itemId === "" || root.itemId === root.likedFor) return
        root.likedFor = root.itemId
        const m = MusicApi.likedMemo[root.itemId]
        root.liked = m === true
        if (m === undefined) likedAsk.restart()
    }
    Timer { id: likedAsk; interval: 700
        onTriggered: { const id = root.itemId; if (id) MusicApi.isLiked(id, v => { if (root.itemId === id) root.liked = v }) } }
    function refreshPlayer(): void {
        if (EchoPlayer.engine === "soloist") {      // Soloist pushes its state, nothing is polled
            const was = root.itemId
            root.player = SoloistPlayer.shape
            Playback.feed(root.player); root.resolveContext()
            root.askLiked()
            return
        }
        MusicApi.player(p => {
            const was = root.itemId
            root.player = p
            Playback.feed(p)
            root.resolveContext()
            root.askLiked()
        })
    }
    Connections { target: SoloistPlayer; function onShapeChanged() { if (EchoPlayer.engine === "soloist") root.refreshPlayer() } }
    Timer { interval: 4000; repeat: true; running: root.active && MusicApi.signedIn && !MusicApi.limited && EchoPlayer.engine !== "soloist"; onTriggered: root.refreshPlayer() }
    function addCurrentToPlaylist(): void {
        const it = root.player?.item
        if (!it || !it.uri) { root.tell("Nothing playing to add"); return }
        root.pickTrack = it
    }
    // the + next to the playing song, like Spotify's: + saves it to Liked Songs; once saved (green tick) it opens
    // "Save in": Liked Songs and your playlists, ticked where it already is
    // share: the open.spotify.com link of a song / playlist / album / artist goes on the clipboard
    property string copiedId: ""
    function share(kind: string, id: string): void {
        if (!id) return
        CoverFetch.copyText("https://open.spotify.com/" + (kind === "song" ? "track" : kind) + "/" + id)
        root.copiedId = id; copiedReset.restart()
        root.tell((kind === "song" || kind === "track" ? "Song" : kind.charAt(0).toUpperCase() + kind.slice(1)) + " link copied")
    }
    Timer { id: copiedReset; interval: 1600; onTriggered: root.copiedId = "" }
    function plus(): void {
        if (root.itemId === "") return
        if (!root.liked) { root.liked = true; MusicApi.setLiked(root.itemId, true); root.tell("Added to Liked Songs"); return }
        root.addCurrentToPlaylist()
    }
    function toggleLike(): void {
        if (root.itemId === "") return
        root.liked = !root.liked
        MusicApi.setLiked(root.itemId, root.liked)
        root.tell(root.liked ? "Added to Liked Songs" : "Removed from Liked Songs")
    }
    // the shuffle button goes round three ways, like Spotify's: off -> shuffle -> smart shuffle (shuffle, plus new songs
    // that fit now and then, marked with a sparkle) -> off
    readonly property bool smartShuffle: root.shuffle && root.suggest
    function toggleShuffle(): void {
        if (!root.shuffle) { root.suggest = false; root.setShuffleOn(true); root.tell("Shuffle on") }
        else if (!root.suggest) { root.suggest = true; root.tell("Smart shuffle on") }
        else { root.suggest = false; root.setShuffleOn(false); root.tell("Shuffle off") }
    }
    function setShuffleOn(on: bool): void { MusicApi.setShuffle(on); root.player = Object.assign({}, root.player, { shuffle_state: on }); root.wantShuffle = on; root.saveUi() }
    function cycleRepeat(): void {
        const next = root.repeat === "off" ? "context" : (root.repeat === "context" ? "track" : "off")
        MusicApi.setRepeat(next); root.player = Object.assign({}, root.player, { repeat_state: next }); root.wantRepeat = next; root.saveUi()
    }
    Timer { id: volTimer; interval: 180; property int to: 50; onTriggered: { MusicApi.setVolume(to); root.saveUi() } }
    function setVolume(p: int): void { root.volume = p; volTimer.to = p; volTimer.restart(); root.wantVolume = p }

    // shuffle, repeat and the volume come back the way you left them when Orbit starts again
    property bool wantShuffle: false
    property string wantRepeat: "off"
    property int wantVolume: -1
    property bool restored: false
    Timer { id: restoreWait; interval: 1500
        onTriggered: {
            root.restored = true
            if (root.shuffle !== root.wantShuffle) { MusicApi.setShuffle(root.wantShuffle); root.player = Object.assign({}, root.player, { shuffle_state: root.wantShuffle }) }
            if (root.repeat !== root.wantRepeat) { MusicApi.setRepeat(root.wantRepeat); root.player = Object.assign({}, root.player, { repeat_state: root.wantRepeat }) }
            if (root.wantVolume >= 0 && Math.abs(root.volume - root.wantVolume) > 1) { root.volume = root.wantVolume; MusicApi.setVolume(root.wantVolume) }
        } }
    onPlayerChanged: if (!root.restored && root.uiLoaded && root.player && !restoreWait.running) restoreWait.restart()
    // mute remembers where it was: unmuting goes back there (not a fixed 50)
    property int volBeforeMute: 50
    function toggleMute(): void { if (root.volume > 0) { root.volBeforeMute = root.volume; root.setVolume(0) } else root.setVolume(Math.max(5, root.volBeforeMute)) }

    // ---- words ready before you ask: look them up when the song changes, and for the one after it
    readonly property var mp: Playback.player
    readonly property string trackKey: (root.mp?.trackTitle ?? "") + "|" + (root.mp?.trackArtist ?? "")
    function lyricsNow(): void {
        if (!root.mp?.trackTitle) return          // also while the window is closed: the bar's lyric pill needs the words too
        LyricsStore.request(root.mp.trackTitle, root.mp.trackArtist ?? "", root.mp.length ?? 0)
        if (EchoPlayer.engine !== "soloist") MusicApi.playerQueue(q => { const n = (q?.queue ?? [])[0]; if (n) LyricsStore.prefetch(n.name, n.artists?.[0]?.name ?? "", (n.duration_ms ?? 0) / 1000) })
    }
    // with Orbit's own player the queue comes from Soloist itself: look up the next three songs' words ahead of time, slowly
    Connections { target: SoloistPlayer
        function onNextTracksChanged() {
            SoloistPlayer.nextTracks.slice(0, 3).forEach(t => { if (t.name) LyricsStore.prefetch(t.name, t.artists?.[0]?.name ?? "", (t.duration_ms ?? 0) / 1000) })
        } }
    onTrackKeyChanged: { root.skipping = false; lyricsNow(); if (root.sleepEndOfSong && root.trackKey !== root.sleepSong) root.sleepNow() }
    onActiveChanged: if (root.active) { root.load(); root.lyricsNow() }

    // ---- small things
    property string note: ""
    property string noteLabel: ""                  // an action button inside the message ("Undo")
    property var noteFn: null
    function tell(m: string): void { root.noteLabel = ""; root.noteFn = null; root.note = m; noteTimer.interval = 2400; noteTimer.restart() }
    function tellAction(m: string, label: string, fn: var): void { root.note = m; root.noteLabel = label; root.noteFn = fn; noteTimer.interval = 6000; noteTimer.restart() }
    Timer { id: noteTimer; interval: 2400; onTriggered: { root.note = ""; root.noteLabel = ""; root.noteFn = null } }
    property var pickTrack: null
    // ---- editing a playlist of yours (the Edit details sheet)
    property var editList: null
    property var coverOverride: ({})          // playlist id -> the picture you just uploaded (Spotify takes a moment to serve it)
    function canEdit(l: var): bool { return !!l && !!l.id && (l.owner?.id ?? "") !== "" && l.owner.id === (root.me?.id ?? "#") }
    function setCoverOverride(id: string, url: string): void { const o = Object.assign({}, root.coverOverride); o[id] = url; root.coverOverride = o }
    function playlistEdited(id: string, fields: var): void {
        root.lists = root.lists.map(l => l && l.id === id ? Object.assign({}, l, fields) : l)
        root.stack = root.stack.map(e => (e.arg && e.arg.id === id) ? { page: e.page, arg: Object.assign({}, e.arg, fields) } : e)
        root.stash()
    }
    // ---- the one menu: { type: song | list | more | sleep, x, y, and what it is about }
    property var menu: null
    function songMenu(track: var, x: real, y: real, extra: var): void { root.menu = Object.assign({ type: "song", track: track, x: x, y: y }, extra ?? {}) }
    // ---- dragging songs (onto a playlist in the sidebar, or to a new place in your playlist)
    property var dragTracks: []
    property bool dragging: false
    property var pickMany: []
    property bool hasSelection: false         // songs selected on the page (Esc clears them first)
    signal clearSelection()                 // "Add to playlist" for several selected songs (pickTrack is the first)
    // ---- which songs are in which of your playlists (from pages you opened and changes made here), so the picker can
    // tick the playlists a song is already in; song counts move at once when you add or remove
    property var inList: ({})                 // playlist id -> { uri: true }
    property int inListRev: 0
    signal listChanged(string id)             // songs added to / removed from a playlist (its open page reloads)
    function noteListTracks(id: string, uris: var): void { if (!id) return; const m = root.inList; const o = {}; for (const u of uris) o[u] = true; m[id] = o; root.inList = m; root.inListRev++ }
    function isIn(id: string, uri: string): bool { root.inListRev; return !!(root.inList[id] && root.inList[id][uri]) }
    function markIn(id: string, uris: var, on: bool): void {
        const m = root.inList; const o = m[id] ?? {}
        let d = 0
        for (const u of uris) { if (on && !o[u]) { o[u] = true; d++ } else if (!on && o[u]) { delete o[u]; d-- } }
        m[id] = o; root.inList = m; root.inListRev++
        if (d !== 0) root.lists = root.lists.map(l => {
            if (!l || l.id !== id) return l
            const n = Math.max(0, (l.tracks?.total ?? l.items?.total ?? 0) + d)
            return Object.assign({}, l, l.items ? { items: Object.assign({}, l.items, { total: n }) } : { tracks: Object.assign({}, l.tracks ?? {}, { total: n }) })
        })
        root.listChanged(id)
    }
    function addTracksTo(list: var, tracks: var): void {
        const uris = tracks.map(t => t.uri).filter(u => u)
        if (uris.length === 0 || !list) return
        const what = uris.length === 1 ? (tracks[0].name ?? "1 song") : uris.length + " songs"
        root.markIn(list.id, uris, true)
        MusicApi.addManyToPlaylist(list.id, uris, ok => {
            if (ok) root.tellAction("Added " + what + " to " + list.name, "Undo", () => { root.markIn(list.id, uris, false); MusicApi.removeManyFromPlaylist(list.id, uris, null); root.tell("Removed from " + list.name) })
            else { root.markIn(list.id, uris, false); root.tell("Couldn't add to " + list.name) }
        })
    }
    function likeTracks(tracks: var): void {
        for (const t of tracks) if (t?.id) MusicApi.setLiked(t.id, true)
        root.tell(tracks.length === 1 ? "Added to Liked Songs" : "Added " + tracks.length + " songs to Liked Songs")
    }
    property bool miniOpen: false             // the small always-on-top player
    property bool helpOpen: false             // the keyboard shortcuts sheet (?)

    // ---- sleep timer: pause after some minutes, or when the song playing now ends
    property double sleepAt: 0                // wall clock ms, 0 = off
    property bool sleepEndOfSong: false
    property int sleepChoice: 0               // what was picked: minutes, -1 for the end of the song, 0 for off
    property string sleepSong: ""             // the song to finish (its key)
    property int sleepTick: 0                 // bumps every 15 s so "23 min left" stays current
    readonly property bool sleepOn: root.sleepAt > 0 || root.sleepEndOfSong
    readonly property string sleepLeft: { void root.sleepTick; if (root.sleepEndOfSong) return "end of song"; if (root.sleepAt <= 0) return ""; const m = Math.max(1, Math.ceil((root.sleepAt - Date.now()) / 60000)); return m + " min" }
    function setSleep(minutes: int): void {
        root.sleepEndOfSong = false; root.sleepAt = 0; root.sleepChoice = minutes
        if (minutes > 0) { root.sleepAt = Date.now() + minutes * 60000; root.tell("Sleep timer set for " + minutes + " min") }
        else if (minutes < 0) { root.sleepEndOfSong = true; root.sleepSong = root.trackKey; root.tell("Sleep timer set for end of song") }
        else root.tell("Sleep timer off")
    }
    function sleepNow(): void {
        root.sleepAt = 0; root.sleepEndOfSong = false; root.sleepChoice = 0
        if (Playback.isPlaying) Playback.toggle()
        root.tell("Sleep timer: paused")
    }
    Timer { interval: 15000; repeat: true; running: root.sleepAt > 0; onTriggered: root.sleepTick++ }
    Timer { interval: 1000; repeat: true; running: root.sleepAt > 0; onTriggered: if (Date.now() >= root.sleepAt) root.sleepNow() }
    property real miniX: -1
    property real miniY: -1

    // ---- Mix: songs from all over your playlists, and other songs by the artist playing, queued a few ahead
    property bool mix: false
    property var mixSeen: ({})
    property int mixTick: 0
    property double mixAt: 0
    function toggleMix(): void {
        root.mix = !root.mix
        if (root.mix) {
            root.mixSeen = ({})
            root.tell("Mix on")
            for (let i = 0; i < 4; i++) mixTimer.start()
            root.mixFill()
        } else root.tell("Mix is off")
    }
    function mixQueue(t: var): void {
        if (!t || !t.uri || root.mixSeen[t.uri]) return
        const s = root.mixSeen; s[t.uri] = true; root.mixSeen = s
        root.know([t]); MusicApi.queue(t.uri)
    }
    function mixPick(tracks: var): var {
        const fresh = (tracks ?? []).filter(t => t && t.uri && t.uri.startsWith("spotify:track:") && !t.is_local && !root.mixSeen[t.uri])
        return fresh.length > 0 ? fresh[Math.floor(Math.random() * fresh.length)] : null
    }
    function mixOne(): void {
        const fromLibrary = (root.mixTick++ % 2) === 0
        if (fromLibrary) {
            const ls = root.lists.filter(l => l && l.id)
            if (ls.length === 0) return
            const l = ls[Math.floor(Math.random() * ls.length)]
            MusicApi.playlistItems(l.id, t => root.mixQueue(root.mixPick(t)), null)
        } else {
            const name = (Playback.player?.trackArtist ?? "").split(",")[0].trim()
            if (name.length === 0) return
            MusicApi.search(name, r => {
                const a = (r?.artists?.items ?? [])[0]
                if (a) MusicApi.artistTop(a.id, t => root.mixQueue(root.mixPick(t)))
            })
        }
    }
    function mixFill(): void { if (root.mix && Date.now() - root.mixAt > 2500) { root.mixAt = Date.now(); root.mixOne() } }
    Timer { id: mixTimer; interval: 700; repeat: true; property int n: 0
        onRunningChanged: if (running) n = 0
        onTriggered: { root.mixOne(); if (++n >= 4) stop() } }
    Connections { target: SoloistPlayer; function onStarted() { if (root.mix && SoloistPlayer.nextTracks.length < 5) root.mixFill() } }
    // every song seen (pages, search, top lists): "Playing next" shows names and covers for songs Orbit queues by uri
    // ---- playlists to make: a file, ~/.local/state/umbra-music/make-playlist.json, { name, description, songs: [[title, artist]] }.
    // Once you're signed in Orbit finds each song, makes the playlist on your account, opens it, and marks the file
    // done so it is made once.
    readonly property string importPath: root.home + "/make-playlist.json"
    property bool importTried: false
    property var imp: null
    property var impUris: []
    property int impAt: 0
    Timer { running: MusicApi.signedIn && root.lists.length > 0 && !root.importTried; interval: 5000; onTriggered: root.tryImport() }
    Connections { target: MusicApi; function onSignedInChanged() { if (MusicApi.signedIn) root.importTried = false } }   // (signed in again: covers can go up now)
    function tryImport(): void {
        root.importTried = true
        if (root.imp) return                   // (one is being made right now)
        MusicApi.readRaw(root.importPath, text => {
            let all = null; try { all = JSON.parse(text) } catch (e) {}
            if (!all) return
            root.impAll = Array.isArray(all) ? all : [all]
            // ("tidy" / "addToLibrary" are the current names of "prune" / "restore")
            for (const x of root.impAll) { if (x?.tidy && !x.prune) x.prune = x.tidy; if (x?.cut && !x.prune) x.prune = x.cut; if (x?.trim && !x.prune) x.prune = x.trim; if (x?.addToLibrary && !x.restore) x.restore = x.addToLibrary }
            // covers that didn't go up last time (Spotify wants one more permission for covers: sign in again once)
            for (const x of root.impAll) if (x && x.done && x.playlist) root.applyCover(x, x.playlist)
            // { "restore": "<playlist id>" } puts a playlist back in your library (follows it again)
            for (const x of root.impAll) if (x && x.restore && !x.done) {
                const r = x
                const ok = () => { r.done = true; Disk.write(root.importPath, JSON.stringify(root.impAll, null, 1)); root.tell("Put " + (r.name ?? "a playlist") + " in your library"); root.load(true) }
                // (Spotify's 2026 library endpoint first, the old follow endpoint if that one is refused)
                MusicApi.call("PUT", "/me/library?uris=" + encodeURIComponent("spotify:playlist:" + r.restore), null, st => {
                    if (st >= 200 && st < 300) { ok(); return }
                    MusicApi.call("PUT", "/playlists/" + r.restore + "/followers", null, st2 => {
                        if (st2 >= 200 && st2 < 300) ok(); else console.log("[import] couldn't put " + r.restore + " in your library: " + st + "/" + st2)
                    })
                })
            }
            root.nextPrune()
            root.nextImport()
        })
    }
    // one search every 1.6 s, to stay well inside Spotify's request limit
    // (one search every 2.5 s: the app's own request budget is 45 a minute and the rest of the window needs some too.
    // A search that was dropped or rate limited is tried again later instead of counting the song as not found.)
    Timer { id: impStep; interval: 2500; repeat: true
        onTriggered: {
            const j = root.imp; if (!j) { stop(); return }
            if (MusicApi.limited || root.impBusy) return                // (Spotify said slow down: wait it out)
            if (root.impAt >= j.songs.length) { stop(); root.finishImport(); return }
            const at = root.impAt, s = j.songs[at], t = s[0], a = s[1]
            root.impBusy = true
            impBusyWait.restart()                                       // (an answer that never comes doesn't stall it)
            MusicApi.call("GET", "/search?type=track&limit=10&q=" + encodeURIComponent("track:\"" + t + "\" artist:\"" + a + "\""), null, (st, r) => {
                root.impBusy = false
                if (root.imp !== j) return
                if (st !== 200 && ++root.impFails < 6) return            // dropped / 429: the same song again next tick
                root.impFails = 0
                root.impAt = at + 1
                const items = (r?.tracks?.items ?? []).filter(x => x)
                const low = x => String(x ?? "").toLowerCase()
                const hit = items.find(x => (x.artists ?? []).some(y => low(y.name).includes(low(a).split(",")[0]))) ?? items[0]
                if (hit && root.impUris.indexOf(hit.uri) < 0) { root.know([hit]); root.impUris = root.impUris.concat([hit.uri]) }
                else if (!hit) console.log("[import] not found: " + t + " — " + a)
            })
        } }
    property var impAll: []
    property bool impBusy: false
    property int impTries: 0
    property int impFails: 0
    // the next playlist in the file not made yet; with "top": true your most played songs (last 4 weeks, 6 months and
    // all time, most played first) go in before the listed ones
    function nextImport(): void {
        const j = root.impAll.find(x => x && !x.done && ((x.songs?.length ?? 0) > 0 || x.top || (x.from?.length ?? 0) > 0))
        if (!j) { root.nextPrune(); return }
        console.log("[import] making \"" + j.name + "\"")
        root.imp = j; root.impUris = []; root.impAt = 0
        root.tell("Making " + j.name)
        if (!j.top) { root.impFrom(); return }
        const ranges = ["short_term", "medium_term", "long_term"], got = {}
        let left = ranges.length
        impTopWait.restart()      // (if Spotify doesn't answer, the listed songs still go in)
        for (const r of ranges) MusicApi.call("GET", "/me/top/tracks?limit=50&time_range=" + r, null, (s, js) => {
            got[r] = s === 200 ? (js?.items ?? []).filter(x => x?.uri) : []
            if (--left > 0 || !impTopWait.running) return
            impTopWait.stop()
            const u = []
            // (songs named in "skip" stay out, even when they are among your most played)
            const skip = (j.skip ?? []).map(x => String(x).toLowerCase())
            for (let i = 0; i < 50; i++) for (const rr of ranges) { const t = got[rr][i]; if (t && u.indexOf(t.uri) < 0 && u.length < (j.topCount ?? 60) && skip.indexOf(String(t.name).toLowerCase()) < 0) { u.push(t.uri); root.know([t]) } }
            console.log("[import] " + u.length + " of your most played songs")
            root.impUris = u
            root.impFrom()
        })
    }
    Timer { id: impBusyWait; interval: 20000; onTriggered: root.impBusy = false }
    Timer { id: impRetry; interval: 60000; onTriggered: root.finishImport() }
    Timer { id: impTopWait; interval: 15000; onTriggered: { console.log("[import] no answer for your top songs: going on without them"); root.impFrom() } }
    // "from": [{ "playlist": "Road trip", "newest": 40 }] also takes the songs you added most recently to one of your
    // playlists (matched by name, ignoring case); then the listed songs are looked up
    function impFrom(): void {
        const j = root.imp; if (!j) return
        const want = (j.from ?? []).slice()
        const step = () => {
            const f = want.shift()
            if (!f) { impStep.start(); return }
            const low = x => String(x ?? "").toLowerCase().trim()
            const pl = (f.id ? { id: f.id, name: f.playlist ?? "your playlist" } : null)
                       ?? root.lists.find(p => low(p?.name) === low(f.playlist)) ?? root.lists.find(p => low(p?.name).includes(low(f.playlist)))
            if (!pl) { console.log("[import] no playlist called " + f.playlist); step(); return }
            const rows = []
            const page = off => MusicApi.call("GET", "/playlists/" + pl.id + "/items?limit=100&offset=" + off, null, (s, js) => {
                if (root.imp !== j) return
                for (const r of (s === 200 ? js?.items ?? [] : [])) { const t = r?.item ?? r?.track; if (t?.uri && String(t.uri).startsWith("spotify:track:")) rows.push({ at: r.added_at ?? "", t: t }) }
                if (s === 200 && js?.next && off < 900) { page(off + 100); return }
                rows.sort((a, b) => a.at < b.at ? 1 : a.at > b.at ? -1 : 0)
                const skip = (j.skip ?? []).map(x => String(x).toLowerCase())
                const u = root.impUris.slice(); let n = 0
                for (const r of rows) { if (n >= (f.newest ?? 40)) break; if (u.indexOf(r.t.uri) < 0 && skip.indexOf(String(r.t.name).toLowerCase()) < 0) { u.push(r.t.uri); root.know([r.t]); n++ } }
                console.log("[import] " + n + " newest songs from " + pl.name)
                root.impUris = u
                step()
            })
            page(0)
        }
        step()
    }
    function finishImport(): void {
        const j = root.imp, uris = root.impUris
        root.imp = null
        if (!j || uris.length === 0) { root.tell("Couldn't find those songs"); return }
        // "into": a playlist id adds the songs to that playlist (songs already in it are left out) instead of making one
        const all = uris.slice()                // (everything found, for "like": true)
        let into = j.into ? root.lists.find(x => x?.id === j.into) : null
        const make = cb => {
            if (!j.into) { MusicApi.newPlaylist(j.name, cb); return }
            // (your library list can be an old saved copy without it: ask Spotify for the playlist itself)
            if (!into) { MusicApi.call("GET", "/playlists/" + j.into + "?fields=id,name,uri,images,owner", null, (st, pj) => { if (st === 200 && pj?.id) { into = pj; make(cb) } else cb(null) }); return }
            const inIt = []
            const page = off => MusicApi.call("GET", "/playlists/" + into.id + "/items?limit=100&offset=" + off, null, (s, js) => {
                for (const r of (s === 200 ? js?.items ?? [] : [])) { const t = r?.item ?? r?.track; if (t?.uri) inIt.push(t.uri) }
                if (s === 200 && js?.next && off < 5000) { page(off + 100); return }
                uris.splice(0, uris.length, ...uris.filter(u => inIt.indexOf(u) < 0))
                cb(into)
            })
            page(0)
        }
        make(p => {
            if (!p) {
                // (Spotify said "too many requests": try again in a minute, a few times, before giving up)
                if (++root.impTries <= 10) { console.log("[import] couldn't make " + j.name + " yet, trying again in a minute"); root.imp = j; impRetry.restart(); return }
                root.tell("Couldn't make the playlist"); return
            }
            root.impTries = 0
            root.applyCover(j, p.id)
            const f = {}                       // "public": true shows it on your profile
            if (j.description && !j.into) f.description = j.description
            if (j.public) f.public = true
            if (Object.keys(f).length > 0) MusicApi.editPlaylist(p.id, f, null)
            MusicApi.addManyToPlaylist(p.id, uris, ok => {
                const what = j.into ? "Added " + uris.length + " songs to \u201c" + p.name + "\u201d" : "Made \u201c" + j.name + "\u201d: " + uris.length + " songs"
                root.tell(ok ? what : "Made the playlist, but adding songs failed")
                // "like": true also saves every song to your Liked Songs
                if (j.like) MusicApi.likeMany(all, n => { console.log("[import] liked " + n); root.tell("Saved " + n + " songs to Liked Songs"); MusicApi.bustLiked() })
                root.markIn(p.id, uris, true)
                if (!j.into) root.lists = [p].concat(root.lists)
                root.load(); root.go("playlist", p)
            })
            j.done = true; j.playlist = p.id; j.made = new Date().toISOString()
            Disk.write(root.importPath, JSON.stringify(root.impAll, null, 1))
            Qt.callLater(root.nextImport)
        })
    }
    // "cover": "covers/x.jpg" (next to make-playlist.json) goes up as the playlist's picture, once
    // { "keepOnly": ["Road trip", ...] } (once every playlist is made): removes every other playlist from your library.
    // Your own go to Spotify's "recover playlists" page for 90 days; other people's you can follow again.
    function keepOnly(): void {
        return                                  // (retired: the clean-up ran once; it never runs again by itself)
        const j = root.impAll.find(x => x && x.keepOnly && !x.done)
        if (!j) return
        const low = x => String(x ?? "").toLowerCase().trim()
        const keep = j.keepOnly.map(low)
        for (const x of root.impAll) if (x?.playlist) keep.push("id:" + x.playlist)
        const gone = root.lists.filter(p => p?.id && keep.indexOf(low(p.name)) < 0 && keep.indexOf("id:" + p.id) < 0)
        j.done = true; j.removed = gone.map(p => p.name + " (" + p.id + ")")
        Disk.write(root.importPath, JSON.stringify(root.impAll, null, 1))
        let left = gone.length
        if (left === 0) return
        console.log("[import] removing " + left + " playlists: " + gone.map(p => p.name).join(", "))
        const step = () => {
            const p = gone.shift()
            if (!p) { root.lists = root.lists.filter(l => !j.removed.some(r => r.endsWith("(" + l.id + ")"))); root.stash(); root.tell("Removed " + left + " playlists"); return }
            MusicApi.call("DELETE", "/playlists/" + p.id + "/followers", null, st => {
                if (st >= 200 && st < 300) { step(); return }
                MusicApi.call("DELETE", "/me/library?uris=" + encodeURIComponent("spotify:playlist:" + p.id), null, st2 => {
                    if (!(st2 >= 200 && st2 < 300)) console.log("[import] couldn't remove " + p.name + " (" + st + "/" + st2 + ")")
                    step()
                })
            })
        }
        step()
    }
    // { "prune": "<playlist id>", "artists": [...], "keepFrom": ["<playlist id>"], "keepTop": true }
    // takes songs by those artists out of the playlist, but never one that's in a keepFrom playlist or your most played
    property bool pruning: false
    function nextPrune(): void {
        if (root.pruning) return
        const j = root.impAll.find(x => x && x.prune && !x.done)
        if (!j) return
        root.pruning = true
        const low = x => String(x ?? "").toLowerCase().trim()
        const arts = (j.artists ?? []).map(low)
        const keep = {}
        const items = []
        const pages = (id, off, into, then) => MusicApi.call("GET", "/playlists/" + id + "/items?limit=100&offset=" + off, null, (st, js) => {
            for (const r of (st === 200 ? js?.items ?? [] : [])) { const t = r?.item ?? r?.track; if (t?.uri) { t._at = r.added_at ?? ""; into(t) } }
            if (st === 200 && js?.next && off < 3000) pages(id, off + 100, into, then); else then(st === 200 || off > 0)
        })
        const keepLists = (j.keepFrom ?? []).slice()
        const tops = j.keepTop ? ["short_term", "medium_term", "long_term"] : []
        const gatherKeep = done => {
            const id = keepLists.shift()
            if (id) { pages(id, 0, t => keep[t.uri] = true, () => gatherKeep(done)); return }
            const r = tops.shift()
            if (r) { MusicApi.call("GET", "/me/top/tracks?limit=50&time_range=" + r, null, (st, js) => { for (const t of (js?.items ?? [])) if (t?.uri) keep[t.uri] = true; gatherKeep(done) }); return }
            done()
        }
        gatherKeep(() => pages(j.prune, 0, t => items.push(t), ok => {
            if (!ok) { root.pruning = false; console.log("[import] couldn't read the playlist to tidy"); return }
            const out = items.filter(t => !keep[t.uri] && (t.artists ?? []).length > 0 && arts.indexOf(low(t.artists[0].name)) >= 0).map(t => t.uri)
            // "keepAddedAfter": a time: songs you added yourself since then always stay
            if (j.keepAddedAfter) for (const t of items) if ((t._at ?? "") > j.keepAddedAfter) keep[t.uri] = true
            // "onlyKeep": true takes out everything that isn't in a keepFrom playlist or your most played
            if (j.onlyKeep) for (const t of items) if (!keep[t.uri] && out.indexOf(t.uri) < 0) out.push(t.uri)
            // "maxPerArtist": n keeps only each artist's n biggest songs (Spotify's popularity, else the playlist's order)
            if (j.maxPerArtist > 0) {
                const by = {}
                items.forEach((t, i) => { if (keep[t.uri] || out.indexOf(t.uri) >= 0 || !(t.artists ?? []).length) return
                                          const a = low(t.artists[0].name); (by[a] = by[a] ?? []).push({ t: t, i: i }) })
                for (const a in by) {
                    const l = by[a].sort((x, y) => ((y.t.popularity ?? -1) - (x.t.popularity ?? -1)) || (x.i - y.i))
                    for (const e of l.slice(j.maxPerArtist)) out.push(e.t.uri)
                }
            }
            const uniq = out.filter((u, i) => out.indexOf(u) === i)
            console.log("[import] taking " + uniq.length + " songs out of the playlist")
            const chunks = []; for (let i = 0; i < uniq.length; i += 100) chunks.push(uniq.slice(i, i + 100))
            const step = () => {
                const c = chunks.shift()
                if (!c) {
                    j.done = true; j.removed = uniq.length
                    Disk.write(root.importPath, JSON.stringify(root.impAll, null, 1))
                    MusicApi.bust("/playlists/" + j.prune); root.listChanged(j.prune)
                    root.tell("Removed " + uniq.length + " songs"); root.pruning = false; root.nextPrune(); return
                }
                MusicApi.call("DELETE", "/playlists/" + j.prune + "/items", MusicApi.removeBody(c), st => {
                    if (!(st >= 200 && st < 300)) console.log("[import] removing songs failed: " + st)
                    step()
                })
            }
            step()
        }))
    }
    property bool coverAsked: false
    function applyCover(j: var, id: string): void {
        if (!j?.cover || j.coverSet) return
        const dir = root.importPath.replace(/[\\/][^\\/]*$/, "")
        const path = dir + "/" + j.cover
        CoverTools.jpegBase64(path, b64 => {
        if (!b64) { console.log("[import] no cover at " + path); return }
        MusicApi.uploadCover(id, b64, (ok, st) => {
            if (!ok) {
                console.log("[import] cover for " + j.name + " not set (" + st + ")")
                if ((st === 401 || st === 403) && !root.coverAsked) { root.coverAsked = true; root.tell("Playlist covers need one more Spotify permission: sign out and back in once in Settings > Account") }
                return
            }
            j.coverSet = true
            root.setCoverOverride(id, "file:///" + path.replace(/^\/+/, ""))
            Disk.write(root.importPath, JSON.stringify(root.impAll, null, 1))
        })
        })
    }
    // ---- tooltips: one label for the whole window, over whatever button is hovered
    property var tipOwner: null
    property string tipText: ""
    function showTip(owner: var, text: string): void { root.tipOwner = owner; root.tipText = text }
    function hideTip(owner: var): void { if (root.tipOwner === owner) { root.tipOwner = null; root.tipText = "" } }
    property var known: ({})
    property int knownRev: 0
    function know(list: var): void {
        if (!list || list.length === 0) return
        const k = root.known; let n = 0
        for (const t of list) if (t?.uri && t.name && !k[t.uri]) { k[t.uri] = t; n++ }
        if (n > 0) { root.known = k; root.knownRev++ }
    }
    property var trash: []
    function key(title: string, artist: string): string { return (title + "|" + artist).toLowerCase() }
    function trashed(title: string, artist: string): bool { return root.trash.includes(root.key(title, artist)) }
    function toTrash(t: var): void {
        const k = root.key(t.name, (t.artists ?? [])[0]?.name ?? "")
        if (!root.trash.includes(k)) { root.trash = root.trash.concat([k]); trashFile.setText(JSON.stringify(root.trash)) }
        root.tellAction("Orbit won't play \"" + t.name + "\" again", "Undo", () => root.fromTrash(k))
        if (Playback.player?.trackTitle === t.name) Playback.next()
    }
    function fromTrash(k: string): void { root.trash = root.trash.filter(x => x !== k); trashFile.setText(JSON.stringify(root.trash)) }
    function clearTrash(): void { root.trash = []; trashFile.setText("[]"); root.tell("Orbit can play them again") }
    FileView { id: trashFile; path: root.home + "/trash.json"; onLoaded: { try { root.trash = JSON.parse(trashFile.text()) } catch (e) {} } }
    Timer {
        interval: 600; repeat: true; running: MusicApi.signedIn && root.trash.length > 0 && Playback.isPlaying
        onTriggered: { const p = Playback.player; if (p && root.trashed(p.trackTitle ?? "", (p.trackArtist ?? "").split(",")[0].trim())) { console.log("[skip] trash bin: " + p.trackTitle); Playback.next() } }
    }
    property real loopA: -1
    property real loopB: -1
    Timer {
        interval: 200; repeat: true; running: root.loopB > 0 && Playback.isPlaying
        onTriggered: { const p = Playback.player; if (p) { p.positionChanged(); if (p.position >= root.loopB) p.position = Math.max(0, root.loopA) } }
    }
    function shufflePlus(list: var): void {
        root.tell("Shuffling " + list.name)
        MusicApi.allPlaylistTracks(list.id, tracks => {
            root.know(tracks)
            const u = tracks.map(t => t.uri)
            for (let i = u.length - 1; i > 0; i--) { const j = Math.floor(Math.random() * (i + 1)); const t = u[i]; u[i] = u[j]; u[j] = t }
            if (u.length > 0) { MusicApi.playUris(u); root.tell("Playing a fresh shuffle") }
        })
    }
    // Skipping: the button answers at once (a pulse and a spinner on the play button) even though the song takes
    // a moment to change; the progress line goes back to the start the instant the new song shows.
    property bool skipping: false
    Timer { id: skipTimer; interval: 2500; onTriggered: root.skipping = false }
    function skip(dir: int): void {
        root.skipping = true; skipTimer.restart()
        console.log("[skip] button " + (dir > 0 ? "next" : "previous"))
        if (dir > 0) Playback.next(); else Playback.previous()
    }
    // Play on a playlist or album that is already playing means pause, not start over.
    // the list a click started from (a playlist page, Liked Songs). Soloist plays a list of songs with no Spotify
    // "context", so this is how a page knows the music is its own. Any other play clears it.
    property string fromUri: ""
    // where the music is playing from, for "Playing from …" (a click opens it)
    property var fromItem: null              // { kind, item }
    onFromUriChanged: if (root.fromUri === "") root.fromItem = null
    property var cardItem: null
    readonly property string fromName: root.fromItem ? (root.fromItem.kind === "liked" ? "Liked Songs" : (root.fromItem.item?.name ?? "")) : ""
    function openFrom(): void { const f = root.fromItem; if (!f) return; root.immersive = false; if (f.kind === "liked") root.go("liked", null); else root.go(f.kind, f.item) }
    function playingContext(uri: string): bool { return uri !== "" && (root.ctx?.uri === uri || root.fromUri === uri) && Playback.isPlaying }
    function toggleContext(uri: string): void { if (root.ctx?.uri === uri || root.fromUri === uri) Playback.toggle(); else MusicApi.play(uri, true, "") }
    // a play button on a cover: the bar changes at once, then the music starts
    function playCard(item: var): void {
        if (!item?.uri) return
        if (root.ctx?.uri === item.uri || root.fromUri === item.uri) { Playback.toggle(); return }
        Playback.optimistic(item.name ?? "", item.owner?.display_name ?? root.artistsOf(item), root.artOf(item, true))
        root.cardItem = item
        MusicApi.play(item.uri, true, "")
    }
    // A Spotify playlist / album / artist played through Soloist: Orbit plays the songs of it itself, so only those
    // songs play (handing Spotify the playlist let it add "enhanced" picks and autoplay ones; and it can't start a
    // playlist at a song). Shuffle starts at a random song, like Spotify's.
    function playContextUri(uri: string, startUri: string): void {
        root.tracksOf(uri, ts => {
            if (ts.length === 0) { SoloistPlayer.play(startUri || uri); return }      // nothing readable: let Spotify play it
            const uris = ts.map(t => t.uri)
            let k = startUri ? uris.indexOf(startUri) : (SoloistPlayer.shuffle ? Math.floor(Math.random() * uris.length) : 0)
            MusicApi.playUris(uris, Math.max(0, k))
            root.fromUri = uri
            const type = uri.split(":")[1], id = uri.split(":")[2]
            const it = root.cardItem?.uri === uri ? root.cardItem : (root.lists.find(l => l?.id === id) ?? root.savedAlbums.find(a => a?.id === id) ?? root.ctx?.item ?? null)
            if (it) root.fromItem = { kind: type, item: it }
        })
    }
    // the playable songs of a playlist / album / artist (top songs) / Liked Songs
    function tracksOf(uri: string, done: var): void {
        const p = uri.split(":"), type = p[1], id = p[2]
        const go = list => { const ts = (list ?? []).filter(t => t?.uri && !t.is_local); root.know(ts); done(ts) }
        if (type === "playlist") MusicApi.allPlaylistTracks(id, go)
        else if (type === "album") MusicApi.album(id, (j, t) => go((t ?? []).map(x => Object.assign({ album: { id: j?.id, name: j?.name, images: j?.images ?? [] } }, x))))
        else if (type === "artist") MusicApi.artistTop(id, go)
        else if (type === "collection" || uri === "liked") MusicApi.liked((t, n, fin) => { if (fin) go(t) })
        else done([])
    }
    // ---- the menu of a playlist / album / artist (right-click in Your Library or on a card)
    function openListMenu(kind: string, item: var, x: real, y: real): void { root.menu = { type: "list", kind: kind, item: item, x: x, y: y } }
    function shufflePlay(item: var): void {
        if (EchoPlayer.engine === "soloist") SoloistPlayer.shuffle = true; else MusicApi.setShuffle(true)
        root.player = Object.assign({}, root.player, { shuffle_state: true })
        Playback.optimistic(item.name ?? "", item.owner?.display_name ?? root.artistsOf(item), root.artOf(item, true))
        MusicApi.play(item.uri, true, "")
    }
    function queueAll(item: var): void {
        root.tracksOf(item.uri, ts => {
            for (const t of ts.slice(0, 100)) MusicApi.queue(t.uri)
            root.tell(ts.length > 0 ? "Added " + Math.min(100, ts.length) + " songs to the queue" : "Couldn't read its songs")
        })
    }
    function artistsOf(t: var): string { return (t?.artists ?? []).map(a => a.name).join(", ") }
    function artOf(o: var, big: bool): string { const ov = root.coverOverride[o?.id ?? ""]; if (ov) return ov; const im = o?.album?.images ?? o?.images ?? []; if (im.length === 0) return ""; return big ? im[0].url : im[Math.min(im.length - 1, 1)].url }
    function playItem(item: var, kind: string): void {
        if (kind === "track") MusicApi.play(item.uri, false, "")
        else MusicApi.play(item.uri, true, "")
    }
}
