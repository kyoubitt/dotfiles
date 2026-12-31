import QtQuick
import qs.modules.music

// Ctrl+K: find a song, an artist, an album or a playlist, go to a page, or do something. What you have answers at once,
// Spotify's results come in under it, the best match large on top. With nothing typed: where you were last, and what you
// looked for. Up and Down choose, Tab goes to the next filter, Enter does the lit row, Ctrl+Enter queues a song.
Sheet {
    id: root
    shown: MusicStore.commandOpen
    fromTop: Math.min(96, Math.round(height * 0.09))
    onClosed: MusicStore.commandOpen = false
    readonly property int bar: 72
    readonly property int tabsH: q !== "" ? 52 : 0
    box.width: Math.min(860, width - 32); box.height: bar + tabsH + list.height + foot.height
    property var res: null
    property string resFor: ""                 // the words `res` is for
    property bool eager: false                 // Enter came before Spotify's answer: it is done when that is here
    property int sel: 0
    property int cov: 0                        // which cover, on the line of covers
    property string only: "all"
    readonly property string q: field.text.trim()
    readonly property bool waiting: q.length > 1 && resFor !== q
    onShownChanged: if (shown) { field.text = ""; root.res = null; root.resFor = ""; root.only = "all"; root.sel = 0; root.cov = 0; field.forceActiveFocus() }
    Timer { id: deb; interval: 110; onTriggered: { const s = root.q; if (s.length > 1) MusicApi.search(s, r => { if (root && root.shown && root.q === s) { root.res = r; root.resFor = s; MusicStore.know(r?.tracks?.items ?? []); if (root.eager) { root.eager = false; root.run(root.rows[root.sel]) } } }); else { root.res = null; root.resFor = "" } } }

    function fits(name: string): bool { const n = name.toLowerCase(); return root.q.toLowerCase().split(/\s+/).every(w => n.includes(w)) }
    // an action only comes up when your words start words of it
    function starts(name: string): bool { const n = name.toLowerCase().split(/\s+/); return root.q.toLowerCase().split(/\s+/).every(w => n.some(x => x.startsWith(w))) }
    readonly property var actions: [
        { icon: "home", t: "Home", k: "1", f: () => MusicStore.go("home", null) },
        { icon: "favorite", t: "Liked Songs", k: "2", f: () => MusicStore.go("liked", null) },
        { icon: "bar_chart", t: "Stats", k: "3", w: "top most played", f: () => MusicStore.go("stats", null) },
        { icon: "person", t: "Profile", w: "me you account name picture", f: () => MusicStore.go("profile", null) },
        { icon: "settings", t: "Settings", k: "Ctrl ,", w: "options account look sign out discord", f: () => MusicStore.openSettings("") },
        { icon: "bolt", t: "Shortcuts", k: "?", w: "keys keyboard help", f: () => MusicStore.openSettings("shortcuts") },
        { icon: "queue_music", t: "Show the queue", k: "Q", w: "next", f: () => MusicStore.panel = "queue" },
        { icon: "mic", t: "Lyrics beside the page", w: "words text panel", f: () => MusicStore.panel = "lyrics" },
        { icon: "fullscreen", t: "Lyrics in full screen", k: "W", w: "words text", f: () => MusicStore.immersive = true },
        { icon: "picture_in_picture_alt", t: "Mini player", k: "M", f: () => MusicStore.miniOpen = !MusicStore.miniOpen },
        { icon: "add", t: "New playlist", w: "make create", f: () => root.newList() },
        { icon: "shuffle", t: "Shuffle", k: "S", f: () => MusicStore.toggleShuffle() },
        { icon: "repeat", t: "Repeat", k: "R", f: () => MusicStore.cycleRepeat() },
        ...[[15, "15 minutes"], [30, "30 minutes"], [45, "45 minutes"], [60, "1 hour"], [-1, "end of this song"]].map(x => ({ icon: "bedtime", t: "Sleep timer, " + x[1], w: "stop", f: () => MusicStore.setSleep(x[0]) })),
        ...(MusicStore.sleepOn ? [{ icon: "bedtime", t: "Turn the sleep timer off", f: () => MusicStore.setSleep(0) }] : [])
    ]
    signal newList()

    readonly property var filters: [{ v: "all", l: "All" }, { v: "track", l: "Songs" }, { v: "artist", l: "Artists" }, { v: "album", l: "Albums" }, { v: "playlist", l: "Playlists" }]
    function filter(d: int): void { const n = root.filters.length; root.only = root.filters[(root.filters.findIndex(x => x.v === root.only) + d + n) % n].v }
    onOnlyChanged: { sel = 0; list.contentY = list.originY }
    function clock(ms: real): string { const s = Math.round(ms / 1000); return s > 0 ? Math.floor(s / 60) + ":" + (s % 60 < 10 ? "0" : "") + (s % 60) : "" }

    readonly property var rows: {
        const out = [], add = (head, l) => l.forEach((x, i) => out.push(Object.assign({ head: i === 0 ? head : "" }, x)))
        const by = it => MusicStore.artistsOf(it)
        const row = (kind, it, mine) => ({ kind: kind, item: it, mine: mine === true, t: it.name ?? "", sub: kind === "track" ? by(it) : kind === "album" ? "Album by " + by(it) : kind === "artist" ? "Artist" : it.owner?.display_name ? "Playlist by " + it.owner.display_name : "Playlist" })
        if (root.q === "") {
            const last = MusicStore.quickTiles.slice(0, 6)
            if (last.length > 0) out.push({ head: "Jump back in", covers: last })
            add("What you looked for", MusicStore.searchHistory.slice(0, 5).map(h => ({ icon: "history", t: h, past: h })))
            return out
        }
        const w = root.q.toLowerCase(), all = root.only === "all", seen = {}
        const found = (kind, l) => (l?.items ?? []).filter(x => x?.id).map(x => row(kind, x))
        // yours first, then Spotify's
        let pool = MusicStore.libraryItems.filter(x => root.fits(x.item.name ?? "")).map(x => row(x.kind, x.item, true))
            .concat(found("track", root.res?.tracks), found("artist", root.res?.artists), found("album", root.res?.albums), found("playlist", root.res?.playlists))
            .filter(x => x.item?.id && !seen[x.kind + x.item.id] && (seen[x.kind + x.item.id] = true))
        const acts = root.actions.filter(a => root.starts(a.t + " " + (a.w ?? ""))).slice(0, 4)
        if (!all) add("", pool.filter(x => x.kind === root.only))
        else {
            // typed the name of an action: it is what you want
            const act = w.length > 2 ? acts.filter(a => a.t.toLowerCase().startsWith(w)) : []
            add("Actions", act)
            // the best match: what is called just that, then what starts with it (an artist before a song), then Spotify's first song
            const rank = x => { const n = x.t.toLowerCase(), k = x.kind === "artist" ? 0 : x.mine ? 1 : x.kind === "track" ? 2 : 3; return n === w ? k : n.startsWith(w) && (x.mine || x.kind === "artist") ? 10 + k : 99 }
            let best = null
            if (w.length > 1) { for (const x of pool) if (!best || rank(x) < rank(best)) best = x; if (best && rank(best) === 99) best = pool.find(x => x.kind === "track") ?? best }
            if (best) { out.push(Object.assign({}, best, { head: "Best match", best: true })); pool = pool.filter(x => x !== best) }
            add("Songs", pool.filter(x => x.kind === "track").slice(0, 4))
            add("Artists", pool.filter(x => x.kind === "artist").slice(0, 3))
            add("Albums and playlists", pool.filter(x => x.kind === "album" || x.kind === "playlist").slice(0, 4))
            if (act.length === 0) add("Actions", acts)
        }
        if (root.q.length > 1 && pool.length > 0) out.push({ head: "", all: true, icon: "search", t: "See all results for “" + root.q + "”", k: "Shift Enter", f: () => root.seeAll() })
        return out
    }
    onQChanged: { sel = 0; cov = 0; eager = false; if (q === "") only = "all"; deb.restart() }
    onRowsChanged: if (sel >= rows.length) sel = Math.max(0, rows.length - 1)
    function enqueue(t: var): void { MusicStore.know([t]); MusicApi.queue(t.uri); MusicStore.tell("Added to the queue") }
    function seeAll(): void { MusicStore.query = root.q; MusicStore.go("search", null) }
    function open(kind: string, it: var): void {
        MusicStore.commandOpen = false; MusicStore.immersive = false
        if (root.q.length > 1) MusicStore.query = root.q
        if (kind === "track") { Playback.optimistic(it.name ?? "", MusicStore.artistsOf(it), MusicStore.artOf(it, true)); MusicApi.play(it.uri, false, "") }
        else MusicStore.go(kind, kind === "liked" ? null : it)
    }
    function run(r: var): void {
        if (!r) return
        if (r.past) { field.text = r.past; return }
        if (r.covers) { const c = r.covers[root.cov]; if (c) root.open(c.kind, c.item); return }
        if (r.kind) { root.open(r.kind, r.item); return }
        const f = r.f
        MusicStore.commandOpen = false
        f()
    }
    // Enter: a row of the words before these is not what you mean, so it waits for the answer
    function enter(): void { const r = root.rows[root.sel]; if (root.waiting && !MusicApi.limited && (!r || (r.kind && !r.mine) || r.all)) root.eager = true; else root.run(r) }
    function move(d: int): void { const n = root.rows.length; if (n > 0) { root.sel = (root.sel + d + n) % n; if (root.sel === 0) list.positionViewAtBeginning(); else list.positionViewAtIndex(root.sel, ListView.Contain) } }

    OrbitIcon { x: 24; y: 24; name: "search"; size: 24; color: OrbitStyle.sub }
    TextInput {
        id: field
        x: 64; y: 0; width: parent.width - x - 64; height: root.bar; verticalAlignment: TextInput.AlignVCenter
        color: OrbitStyle.text; selectionColor: OrbitStyle.button; selectedTextColor: OrbitStyle.ink; font.family: "Inter"; font.pixelSize: 22; font.weight: 500; font.hintingPreference: Font.PreferNoHinting; clip: true; selectByMouse: true
        Keys.onPressed: e => {
            const enter = e.key === Qt.Key_Return || e.key === Qt.Key_Enter, r = root.rows[root.sel]
            if (e.key === Qt.Key_Escape) MusicStore.commandOpen = false
            else if (e.key === Qt.Key_Down) root.move(1)
            else if (e.key === Qt.Key_Up) root.move(-1)
            else if (e.key === Qt.Key_Tab) { if (root.q !== "") root.filter(1); else root.move(1) }
            else if (e.key === Qt.Key_Backtab) { if (root.q !== "") root.filter(-1); else root.move(-1) }
            else if (r?.covers && (e.key === Qt.Key_Right || e.key === Qt.Key_Left)) root.cov = Math.max(0, Math.min(r.covers.length - 1, root.cov + (e.key === Qt.Key_Right ? 1 : -1)))
            else if (enter && (e.modifiers & Qt.ControlModifier)) { const t = r?.kind === "track" ? r.item : (root.res?.tracks?.items ?? [])[0]; if (t) root.enqueue(t) }
            else if (enter && (e.modifiers & Qt.ShiftModifier)) { if (root.q.length > 1) { MusicStore.commandOpen = false; root.seeAll() } }
            else if (enter) root.enter()
            else return
            e.accepted = true
        }
        Label { visible: field.text === ""; height: root.bar; size: 22; text: "What do you want to hear?"; color: OrbitStyle.faint }
    }
    IconButton { visible: field.text !== ""; anchors.right: parent.right; anchors.rightMargin: 16; y: 16; icon: "close"; size: 20; tip: "Clear"; onTapped: { field.text = ""; field.forceActiveFocus() } }
    Tabs { visible: root.q !== ""; x: 12; y: root.bar - 4; model: root.filters; value: root.only; onPicked: v => { root.only = v; field.forceActiveFocus() } }

    ListView {
        id: list
        y: root.bar + root.tabsH; width: parent.width; height: Math.min(Math.max(contentHeight, none.visible ? 72 : 0), root.height - root.fromTop - y - foot.height - 32)
        clip: true; boundsBehavior: Flickable.StopAtBounds
        model: root.rows
        delegate: Item {
            id: row
            required property var modelData
            required property int index
            readonly property bool lit: root.sel === index
            readonly property bool best: modelData.best === true
            readonly property int headH: modelData.head ? 36 : 0
            readonly property int bodyH: modelData.covers ? line.cell + 64 : best ? 104 : modelData.kind ? 60 : 48
            readonly property int art: best ? 80 : 44
            width: list.width; height: headH + bodyH
            Label { visible: row.headH > 0; x: 24; height: 36; size: 14; text: row.modelData.head ?? ""; color: OrbitStyle.sub }

            // where you were last: covers next to each other, Left and Right choose
            Row {
                id: line
                readonly property int cell: Math.floor((row.width - 48 - 5 * 16) / 6)
                visible: !!row.modelData.covers; x: 24; y: row.headH + 6; spacing: 16
                Repeater { model: row.modelData.covers ?? []
                    delegate: Item { id: c; required property var modelData; required property int index
                        readonly property bool here: row.lit && root.cov === index
                        width: line.cell; height: line.cell + 50
                        Rectangle { x: -8; y: -8; width: parent.width + 16; height: parent.height + 6; radius: OrbitStyle.radius; color: c.here ? OrbitStyle.picked : "transparent" }
                        Cover { size: line.cell; round: c.modelData.kind === "artist"; icon: c.modelData.kind === "liked" ? "favorite" : c.modelData.kind === "artist" ? "person" : "music_note"; url: c.modelData.kind === "liked" ? "" : MusicStore.artOf(c.modelData.item, true) }
                        Label { y: line.cell + 8; width: parent.width; height: 24; size: 14; text: c.modelData.item?.name ?? ""; horizontalAlignment: c.modelData.kind === "artist" ? Text.AlignHCenter : Text.AlignLeft }
                        HoverHandler { onPointChanged: { root.sel = row.index; root.cov = c.index } }
                        Hit { anchors.fill: parent; onTapped: root.open(c.modelData.kind, c.modelData.item) } } }
            }

            Item {
                id: body
                visible: !row.modelData.covers; y: row.headH; width: parent.width; height: row.bodyH
                Rectangle { x: 12; width: parent.width - 24; height: parent.height; radius: OrbitStyle.radius; color: row.lit ? OrbitStyle.picked : "transparent" }
                HoverHandler { onPointChanged: root.sel = row.index }
                Hit { anchors.fill: parent; onTapped: root.run(row.modelData) }
                Loader { x: 24; anchors.verticalCenter: parent.verticalCenter; active: !!row.modelData.kind; sourceComponent: Cover { size: row.art; round: row.modelData.kind === "artist"; icon: row.modelData.kind === "artist" ? "person" : "music_note"; url: MusicStore.artOf(row.modelData.item, true) } }
                OrbitIcon { visible: !!row.modelData.icon; x: 35; anchors.verticalCenter: parent.verticalCenter; name: row.modelData.icon ?? "close"; size: 22; color: OrbitStyle.sub }
                Column {
                    x: row.best ? 124 : 84; width: end.x - x - 16; anchors.verticalCenter: parent.verticalCenter
                    Label { width: parent.width; height: row.best ? 36 : 24; size: row.best ? 28 : 16; text: row.modelData.t ?? ""; color: row.modelData.all ? OrbitStyle.sub : OrbitStyle.text }
                    Label { visible: !!row.modelData.sub; width: parent.width; height: 22; size: row.best ? 16 : 14; text: row.best && row.modelData.kind === "track" ? "Song by " + row.modelData.sub : row.modelData.sub ?? ""; color: OrbitStyle.sub }
                }
                Row {
                    id: end
                    anchors { right: parent.right; rightMargin: 24; verticalCenter: parent.verticalCenter } spacing: 4
                    IconButton { visible: row.lit && row.modelData.kind === "track"; icon: "queue_music"; tip: "Add to queue, Ctrl Enter"; onTapped: root.enqueue(row.modelData.item) }
                    IconButton { visible: row.lit && !!row.modelData.kind && !!row.modelData.item?.uri; icon: "play_arrow"; fill: 1; tip: "Play"; onTapped: { const d = row.modelData; if (d.kind === "track") root.open("track", d.item); else { MusicStore.commandOpen = false; MusicStore.playCard(d.item) } } }
                    IconButton { visible: row.lit && !!row.modelData.past; icon: "close"; size: 18; tip: "Forget it"; onTapped: MusicStore.forgetSearch(row.modelData.past) }
                    Label { visible: text !== ""; height: 40; size: 14; elide: Text.ElideNone; color: OrbitStyle.sub; text: row.modelData.kind === "track" ? root.clock(row.modelData.item?.duration_ms ?? 0) : row.modelData.k ?? "" }
                }
            }
        }
    }
    Label { id: none; visible: root.q !== "" && root.rows.length === 0; x: 24; y: list.y; width: parent.width - 48; height: 64; color: OrbitStyle.sub
        text: root.q.length < 2 ? "Type one more letter" : root.waiting ? "Looking on Spotify" : root.res === null ? "Spotify didn’t answer. Check your connection, then change a letter to try again." : "Nothing found for “" + root.q + "”. Check the spelling or use fewer words." }

    // ---- the keys that work here
    Row {
        id: foot
        x: 24; y: list.y + list.height; height: 48; spacing: 24
        Repeater { model: root.q === "" ? [["Enter", "Open"], ["↑ ↓ ← →", "Choose"], ["Esc", "Close"]] : [["Enter", root.rows[root.sel]?.kind === "track" ? "Play" : "Open"], ["↑ ↓", "Choose"], ["Tab", "Next filter"]].concat((root.res?.tracks?.items ?? []).length > 0 ? [["Ctrl Enter", "Add to queue"]] : [])
            Row { id: k; required property var modelData; spacing: 8
                Label { height: 48; size: 14; text: k.modelData[0]; color: OrbitStyle.text; elide: Text.ElideNone }
                Label { height: 48; size: 14; text: k.modelData[1]; color: OrbitStyle.sub; elide: Text.ElideNone } } }
    }
}
