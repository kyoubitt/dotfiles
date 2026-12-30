import QtQuick
import Quickshell.Widgets
import qs.modules.music.orbit
import qs.modules.music

// What you play most (4 weeks, 6 months, all time). Each range is kept on disk by the API layer, so it opens at once and
// still shows while Spotify is limiting requests. The other ranges are fetched one at a time, a moment apart.
Flickable {
    id: root
    property string range: "short_term"
    property var artistsBy: ({})
    property var tracksBy: ({})
    property bool asked: false
    contentHeight: col.implicitHeight + 64
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    readonly property real dpr: Screen.devicePixelRatio

    readonly property var artists: artistsBy[range] ?? []
    readonly property var tracks: tracksBy[range] ?? []
    readonly property bool empty: asked && artists.length === 0 && tracks.length === 0
    readonly property bool wide: width >= 1000
    readonly property var topAlbum: tracks.length > 0 ? tracks[0].album : null

    // the genres of the artists you play, counted (no extra requests)
    readonly property var genres: {
        const n = {}
        for (const a of artists) for (const g of (a.genres ?? [])) n[g] = (n[g] ?? 0) + 1
        return Object.keys(n).sort((x, y) => n[y] - n[x]).slice(0, 10).map(g => ({ g: g, n: n[g] }))
    }

    function load(r: string): void {
        MusicApi.topArtists(r, a => { if (!root) return; const m = Object.assign({}, root.artistsBy); m[r] = a; root.artistsBy = m; root.asked = true })
        MusicApi.topTracks(r, t => { if (!root) return; const m = Object.assign({}, root.tracksBy); m[r] = t; root.tracksBy = m; root.asked = true })
    }
    onRangeChanged: if (!(range in artistsBy)) load(range)
    Component.onCompleted: { load(range); warm.start() }
    // the other two ranges, one after the other, so all three are saved and every chip works afterwards
    property var pending: ["medium_term", "long_term"]
    Timer { id: warm; interval: 2500; repeat: true
        onTriggered: { if (root.pending.length === 0 || MusicApi.limited) { stop(); return } const r = root.pending[0]; root.pending = root.pending.slice(1); if (!(r in root.artistsBy)) root.load(r) } }

    Column {
        id: col
        x: 32; y: 24; width: root.width - 64; spacing: 28

        // title and ranges
        Row {
            spacing: 16
            OText { anchors.verticalCenter: parent.verticalCenter; height: 36; width: implicitWidth; text: "Your stats"; font.pixelSize: 28; font.weight: Font.DemiBold; elide: Text.ElideNone }
            Repeater {
                model: [{ v: "short_term", l: "4 weeks" }, { v: "medium_term", l: "6 months" }, { v: "long_term", l: "All time" }]
                delegate: Rectangle {
                    id: rg
                    required property var modelData
                    readonly property bool on: root.range === modelData.v
                    readonly property bool have: (modelData.v in root.artistsBy) && (root.artistsBy[modelData.v].length > 0)
                    anchors.verticalCenter: parent.verticalCenter
                    width: rgText.implicitWidth + 28; height: 36; radius: 18
                    color: on ? Qt.rgba(1, 1, 1, 0.20) : (rgh.hovered ? Qt.rgba(1, 1, 1, 0.10) : "transparent")
                    border.width: 1; border.color: on ? Qt.rgba(1, 1, 1, 0.34) : Qt.rgba(1, 1, 1, 0.16)
                    OText { id: rgText; anchors.centerIn: parent; text: rg.modelData.l; font.pixelSize: 13; elide: Text.ElideNone; opacity: rg.have || rg.on ? 1 : 0.6 }
                    HoverHandler { id: rgh }
                    TapHandler { onTapped: root.range = rg.modelData.v }
                }
            }
        }

        // nothing to show: say why
        Rectangle {
            visible: root.empty; width: parent.width; height: 96; radius: 20
            color: Qt.rgba(1, 0.75, 0.3, 0.08); border.width: 1; border.color: Qt.rgba(1, 0.75, 0.3, 0.35)
            Column { anchors.verticalCenter: parent.verticalCenter; x: 24; width: parent.width - 48; spacing: 4
                OText { width: parent.width; height: 24; text: MusicApi.limited ? "Spotify is limiting requests, so this range isn't saved yet" : "No listening data for this range yet"; font.pixelSize: 16; font.weight: Font.DemiBold }
                OText { width: parent.width; height: 20; font.pixelSize: 13; font.weight: Font.Normal; color: Qt.rgba(1, 1, 1, 0.65)
                    text: MusicApi.limited ? "It loads by itself and is saved once the limit ends, in " + MusicApi.limitLeft + " (" + Qt.formatTime(new Date(MusicApi.blockedUntil), "h:mm AP") + "). Ranges you have opened before stay available." : "Play some music and check back." } }
        }

        // three tiles
        Row {
            visible: !root.empty; spacing: 16; width: parent.width
            Repeater {
                model: [
                    { t: "TOP ARTIST", v: root.artists[0]?.name ?? "—", img: MusicStore.artOf(root.artists[0], true), round: true },
                    { t: "TOP SONG", v: root.tracks[0]?.name ?? "—", img: MusicStore.artOf(root.tracks[0], true), round: false },
                    { t: "TOP ALBUM", v: root.topAlbum?.name ?? "—", img: MusicStore.artOf(root.topAlbum, true), round: false } ]
                delegate: Rectangle {
                    id: tile
                    required property var modelData
                    width: Math.floor((col.width - 32) / 3); height: 120; radius: 20
                    gradient: Gradient { GradientStop { position: 0; color: Qt.rgba(1, 1, 1, 0.10) } GradientStop { position: 1; color: Qt.rgba(1, 1, 1, 0.035) } }
                    border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.18)
                    ClippingRectangle {
                        x: 16; y: 16; width: 88; height: 88; radius: tile.modelData.round ? 44 : 12; color: Qt.rgba(1, 1, 1, 0.08)
                        Image { anchors.fill: parent; source: CoverCache.src(tile.modelData.img); sourceSize: Qt.size(Math.ceil(88 * root.dpr), Math.ceil(88 * root.dpr)); fillMode: Image.PreserveAspectCrop; asynchronous: true; smooth: true; mipmap: true; cache: true }
                    }
                    Column { x: 120; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 120 - 16; spacing: 4
                        OText { width: parent.width; height: 16; text: tile.modelData.t; font.pixelSize: 11; font.letterSpacing: 1.2; color: Qt.rgba(1, 1, 1, 0.5) }
                        OText { width: parent.width; height: 28; text: tile.modelData.v; font.pixelSize: 18; font.weight: Font.DemiBold } }
                }
            }
        }

        // genres
        Column {
            visible: !root.empty && root.genres.length > 0; width: parent.width; spacing: 12
            OText { height: 16; text: "TOP GENRES"; font.pixelSize: 11; font.letterSpacing: 1.2; color: Qt.rgba(1, 1, 1, 0.5) }
            Flow {
                width: parent.width; spacing: 8
                Repeater {
                    model: root.genres
                    delegate: Rectangle {
                        required property var modelData
                        required property int index
                        height: 32; width: gt.implicitWidth + 28; radius: 16
                        color: index === 0 ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(1, 1, 1, 0.07); border.width: 1; border.color: Qt.rgba(1, 1, 1, index === 0 ? 0.34 : 0.16)
                        OText { id: gt; anchors.centerIn: parent; text: modelData.g; font.pixelSize: 13; elide: Text.ElideNone }
                    }
                }
            }
        }

        // artists beside songs (stacked on a narrow window)
        Flow {
            visible: !root.empty; width: parent.width; spacing: 32
            readonly property real colW: root.wide ? Math.floor((width - 32) / 2) : width

            Column {
                width: parent.colW; spacing: 16
                OText { height: 16; text: "TOP ARTISTS"; font.pixelSize: 11; font.letterSpacing: 1.2; color: Qt.rgba(1, 1, 1, 0.5) }
                Flow {
                    width: parent.width; spacing: 20
                    Repeater {
                        model: root.artists.slice(0, 12)
                        delegate: Card2 { required property var modelData; item: modelData; kind: "artist"; artSize: 144 }
                    }
                }
            }
            Column {
                id: songs
                width: parent.colW; spacing: 8
                OText { height: 16; text: "TOP SONGS"; font.pixelSize: 11; font.letterSpacing: 1.2; color: Qt.rgba(1, 1, 1, 0.5) }
                ListView {
                    width: parent.width; height: contentHeight; interactive: false
                    model: root.tracks.slice(0, 15)
                    delegate: TrackRow2 {
                        required property var modelData
                        required property int index
                        track: modelData; number: index + 1; showArt: true; showAlbum: false; showDate: false
                        x: -16; width: songs.width + 32
                        titleX: 80; titleW: Math.max(160, songs.width - 80 - 96);
                    }
                }
            }
        }
    }
}
