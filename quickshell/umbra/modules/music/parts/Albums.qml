import QtQuick
import qs.modules.music

// Albums under a page: an artist's whole list (newest first, by kind, the first rows until you ask for all), or a few.
Column {
    id: root
    property string title: "Albums"
    property var model: []
    property bool whole: false
    property string pick: "all"                 // all | album | single | compilation
    property bool all: false
    function of(k: string): var { return k === "all" ? (root.model ?? []) : (root.model ?? []).filter(a => a?.album_type === k) }
    readonly property var shown: root.of(root.pick)
    onPickChanged: root.all = false
    visible: (model?.length ?? 0) > 0
    spacing: 12
    Label { height: 28; size: 20; text: root.title }
    Tabs { x: -10; visible: root.whole; value: root.pick; onPicked: v => root.pick = v
        model: [{ v: "all", l: "All" }, { v: "album", l: "Albums" }, { v: "single", l: "Singles and EPs" }, { v: "compilation", l: "Compilations" }].filter(m => m.v === "all" || root.of(m.v).length > 0).map(m => ({ v: m.v, l: m.l + " " + root.of(m.v).length })) }
    TileGrid {
        id: grid
        width: root.width; model: root.shown; kind: "album"; big: true; rows: root.whole && !root.all ? 2 : 0
        sub: a => (a?.release_date ?? "").slice(0, 4) + ", " + (a?.album_type === "single" ? ((a?.total_tracks ?? 1) > 3 ? "EP" : "single") : a?.album_type === "compilation" ? "compilation" : "album")
    }
    PushButton { visible: root.whole && root.shown.length > grid.columns * 2; text: root.all ? "Show fewer" : "Show all " + root.shown.length; onTapped: root.all = !root.all }
}
