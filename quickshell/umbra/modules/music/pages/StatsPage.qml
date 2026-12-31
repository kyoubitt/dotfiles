import QtQuick
import qs.modules.music

// What you play (4 weeks, 6 months, all time): numbers, a chart, your artists and songs with how often you played them.
// Which ones are on top comes from Spotify; the counts are Orbit's own (PlayLog). When those go back far enough, they
// decide the order too. Each range is kept on disk by the API layer, so it opens at once.
Page {
    id: root
    property string range: "short_term"
    readonly property int days: ({ short_term: 28, medium_term: 182, long_term: 0 })[range]
    readonly property var log: PlayLog.by[days] ?? null
    readonly property bool whole: log?.whole === true && log.plays > 0          // counted all the way back
    property var artistsBy: ({})
    property var tracksBy: ({})
    property bool asked: false
    readonly property var artists: root.ranked(artistsBy[range] ?? [], a => PlayLog.artist(days, a))
    readonly property var tracks: root.ranked(tracksBy[range] ?? [], t => PlayLog.song(days, t))
    readonly property bool empty: asked && artists.length === 0 && tracks.length === 0 && !((log?.plays ?? 0) > 0)
    function ranked(list: var, count: var): var {
        const l = list.map((x, i) => Object.assign({}, x, { plays: count(x), place: i }))
        return root.whole ? l.sort((a, b) => b.plays - a.plays || a.place - b.place) : l
    }
    function times(n: int): string { return n > 0 ? PlayLog.count(n) + (n === 1 ? " play" : " plays") : "" }
    function key(k: string): bool { return songs.key(k) }

    // the genres of the artists you play, counted (no extra requests)
    readonly property var genres: {
        const n = {}
        for (const a of artists) for (const g of (a.genres ?? [])) n[g] = (n[g] ?? 0) + 1
        return Object.keys(n).sort((x, y) => n[y] - n[x]).slice(0, 10)
    }

    function load(r: string): void {
        MusicApi.topArtists(r, a => { if (!root) return; const m = Object.assign({}, root.artistsBy); m[r] = a; root.artistsBy = m; root.asked = true })
        MusicApi.topTracks(r, t => { if (!root) return; const m = Object.assign({}, root.tracksBy); m[r] = t; root.tracksBy = m; root.asked = true })
    }
    onDaysChanged: PlayLog.ask(days)
    onRangeChanged: { if (!(range in artistsBy)) load(range) }
    Component.onCompleted: { PlayLog.ask(days); PlayLog.pull(); load(range); warm.start() }
    // the other two ranges, one after the other, so all three are saved and every chip works afterwards
    property var pending: ["medium_term", "long_term"]
    Timer { id: warm; interval: 2500; repeat: true
        onTriggered: { if (root.pending.length === 0 || MusicApi.limited) { stop(); return } const r = root.pending[0]; root.pending = root.pending.slice(1); if (!(r in root.artistsBy)) root.load(r) } }

    Tabs { x: -14; value: root.range; onPicked: v => root.range = v
        model: [{ v: "short_term", l: "4 weeks" }, { v: "medium_term", l: "6 months" }, { v: "long_term", l: "All time" }] }
    Skeleton { lead: 32; visible: !root.asked && !root.log; x: -32; width: parent.width + 64 }
    Column {
        visible: root.empty; width: parent.width
        Label { width: parent.width; height: 28; size: 20; text: MusicApi.limited ? "Spotify pauses Orbit right now" : "Nothing here yet" }
        Label { width: parent.width; height: 24; color: OrbitStyle.sub; text: MusicApi.limited ? "This loads by itself in " + MusicApi.limitLeft + ". Ranges you have opened before still show." : "Play some music and look again later" }
    }

    Column {
        visible: (root.log?.plays ?? 0) > 0; width: parent.width; spacing: 4
        Numbers { width: parent.width; model: root.log ? [{ n: PlayLog.count(root.log.plays), l: "songs played" }, { n: PlayLog.long(root.log.ms), l: "of music" }, { n: PlayLog.count(root.log.artists), l: "different artists" }, { n: root.log.hour >= 0 ? Qt.formatTime(new Date(2026, 0, 1, root.log.hour), Qt.locale().timeFormat(Locale.ShortFormat).toLowerCase().includes("ap") ? "h ap" : "HH:mm") : "", l: "is when you listen most" }] : [] }
        Label { visible: !root.whole && !!root.log?.since; width: parent.width; height: 24; size: 14; color: OrbitStyle.faint
            text: "Orbit counts since " + Qt.formatDate(new Date((root.log?.since ?? 0) * 1000), "d MMMM yyyy") + ". Older plays can be added at the bottom of this page." }
    }
    PlayChart { visible: bars.filter(b => b[1] > 0).length > 2; width: parent.width; bars: root.log?.chart ?? []; unit: root.log?.unit ?? "day" }
    TileGrid { visible: root.artists.length > 0; width: parent.width; title: "Artists"; model: root.artists; kind: "artist"; line: true; sub: a => root.times(a?.plays ?? 0) || "Artist" }
    Column {
        visible: root.tracks.length > 0; width: parent.width
        Label { height: 40; size: 20; text: "Songs" }
        SongList { id: songs; x: -32; width: parent.width + 64; numbers: true; plays: (root.log?.plays ?? 0) > 0; songs: root.tracks.slice(0, 30) }
    }
    Column {
        visible: root.genres.length > 0; width: parent.width
        Label { height: 40; size: 20; text: "Genres" }
        Label { width: parent.width; height: implicitHeight; wrapMode: Text.Wrap; elide: Text.ElideNone; lineHeight: 1.4; color: OrbitStyle.sub; text: root.genres.join(", ") }
    }
    Column {
        width: parent.width; spacing: 4
        Label { height: 32; size: 20; text: "Older plays" }
        Label { width: Math.min(parent.width, 720); height: implicitHeight; wrapMode: Text.Wrap; elide: Text.ElideNone; lineHeight: 1.3; color: OrbitStyle.sub
            text: "Spotify can send you everything you ever played. Ask for your extended streaming history on its privacy page. It can take up to 30 days. Then add the zip file here. It stays on this computer." }
        Item { width: 1; height: 8 }
        Row { spacing: 8
            PushButton { text: PlayLog.busy ? "Reading the file" : "Add the file"; busy: PlayLog.busy; onTapped: PlayLog.addFile() }
            PushButton { text: "Ask Spotify for it"; onTapped: Qt.openUrlExternally("https://www.spotify.com/account/privacy/") } }
    }
}
