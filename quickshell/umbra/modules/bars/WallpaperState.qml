pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common
import qs.services

// The wallpaper list, the favourites and history, and the transition asked for by the picker.
// The list comes from scripts/colors/tag_wallpaper_colors.py (every image under ~/Pictures/Wallpapers with
// its colour bucket); applying goes through Wallpapers.apply (switchwall.sh: path, colours, everything else).
Singleton {
    id: root

    readonly property string dir: Quickshell.env("HOME") + "/Pictures/Wallpapers"
    readonly property string cacheDir: Quickshell.env("HOME") + "/.cache/umbra"
    readonly property string thumbDir: Quickshell.env("HOME") + "/.cache/umbra/wallpaper-thumbs"
    readonly property string indexPath: Quickshell.env("HOME") + "/.cache/umbra/wallpaper-index.json"
    readonly property string stateFile: Quickshell.env("HOME") + "/.local/state/umbra-wallpaper.json"
    readonly property var options: Config.options?.bars?.wallpaper ?? ({})
    // `fancy` are drawn by shaders/wallpaper.frag in this order, `simple` by WallpaperStage itself
    readonly property var fancy: [{ v: "sand", l: "Sand" }, { v: "ripple", l: "Ripple" }, { v: "burn", l: "Burn" }, { v: "ink", l: "Ink" }, { v: "curl", l: "Page curl" }, { v: "shatter", l: "Shatter" }, { v: "pixelate", l: "Pixelate" }, { v: "glitch", l: "Glitch" }, { v: "slats", l: "Slats" }, { v: "swirl", l: "Swirl" }]
    readonly property var simple: [{ v: "fade", l: "Fade" }, { v: "zoom", l: "Zoom" }, { v: "circle", l: "Circle" }, { v: "blinds", l: "Blinds" }, { v: "open", l: "From the middle" }, { v: "wipe-l", l: "From the left" }, { v: "wipe-r", l: "From the right" }, { v: "wipe-u", l: "From the top" }, { v: "wipe-d", l: "From the bottom" }]
    readonly property var kinds: fancy.concat(simple).map(k => k.v)
    readonly property string saved: Config.options?.background?.wallpaperPath ?? ""
    readonly property string still: coming || saved                                      // always a picture
    readonly property string video: coming !== "" ? "" : Config.options?.background?.videoPath ?? ""
    // A picked picture is shown at once; switchwall.sh writes it to the settings a moment later.
    property string coming: ""
    property var asked: []                 // picked just now: one of these being saved is no reason to go back to it
    onSavedChanged: if (root.coming !== "" && (root.saved === root.coming || !root.asked.includes(root.saved))) root.coming = ""
    Timer { id: late; interval: 15000; onTriggered: { root.coming = ""; root.asked = [] } }      // never saved: show what is
    property string ahead: ""              // the picker rests on this one: the stages load it already
    readonly property string current: video || still                                     // what was picked
    property bool picking: false           // the picker is open

    property var items: []                 // [{ path, name, color, cs: all its colours, light, mtime, w, h, video }]
    property var thumbReady: ({})          // md5 of the path -> true, once the thumbnail exists

    // The picture to show for a wallpaper: its small thumbnail, or nothing until that exists.
    function thumbUrl(path: string): string {
        const h = Qt.md5(path)
        return root.thumbReady[h] ? "file://" + root.thumbDir + "/" + h + ".jpg" : ""
    }
    property bool loading: false
    property bool ready: false             // favourites and history are read; saving before that would empty them
    property string sortMode: "colour"     // one of sortModes
    readonly property var sortModes: ["colour", "name", "newest", "size"]
    readonly property string fixedKind: root.kinds.includes(root.options.transition) ? root.options.transition : "random"
    readonly property real slow: ({ slow: 1.7, fast: 0.55 })[root.options.speed] ?? 1
    property var favourites: []
    property var history: []
    // How the next picture comes in: written by whoever applies it, read by every stage (one per screen, one in the picker).
    property var change: null
    property string lastKind: ""

    function changeTo(url: string): var {
        if (root.change?.url !== url) root.change = { url: url, kind: root.pickKind(), x: 0.5, y: 0.5, seed: Math.random() * 9 }
        return root.change
    }
    // by chance, but never the same one twice in a row; without motion only a short fade
    function pickKind(): string {
        if (BarStyle.pace === 0) return "fade"
        if (root.fixedKind !== "random") return root.fixedKind
        const pool = root.fancy.map(k => k.v).filter(k => k !== root.lastKind)
        return root.lastKind = pool[Math.floor(Math.random() * pool.length)]
    }
    signal preview(kind: string)           // the settings page shows this one

    function apply(path: string, kind: string, ox: real, oy: real): void {
        if (!path || path === root.current) return
        root.change = { url: String(Qt.resolvedUrl("file://" + Wallpapers.stillOf(path))), kind: kind && kind.length > 0 && root.fixedKind === "random" ? kind : root.pickKind(), x: ox, y: oy, seed: Math.random() * 9 }
        const still = Wallpapers.stillOf(path)
        root.asked = root.asked.concat([still])
        if (still === path) root.coming = path             // a video's picture may not be made yet
        late.restart()
        Wallpapers.apply(path)
        root.history = [path].concat(root.history.filter(h => h !== path)).slice(0, 40)
        root.save()
    }
    function toggleFavourite(path: string): void {
        root.favourites = root.favourites.includes(path) ? root.favourites.filter(f => f !== path) : root.favourites.concat([path])
        root.save()
    }
    function setKind(k: string): void { Config.setNestedValue("bars.wallpaper.transition", k) }
    function cycleSort(): void { root.sortMode = root.sortModes[(root.sortModes.indexOf(root.sortMode) + 1) % root.sortModes.length]; root.save() }

    function refresh(): void {
        if (!thumbs.running) { thumbs.pending = {}; thumbs.running = true }
        if (indexer.running) return
        indexer.buffer = []
        root.loading = true
        indexer.running = true
    }

    // Thumbnails are made in the background (see scripts/wallpaper-thumbs.sh) and announced as they appear.
    Process {
        id: thumbs
        property var pending: ({})
        command: ["bash", Quickshell.shellPath("scripts/wallpaper-thumbs.sh"), root.dir, root.current]
        stdout: SplitParser { onRead: line => { const h = line.trim(); if (h.length === 32) { thumbs.pending[h] = true; flush.restart() } } }
        onExited: flush.restart()
    }
    Timer { id: flush; interval: 150; onTriggered: root.thumbReady = Object.assign({}, root.thumbReady, thumbs.pending) }

    Process {
        id: indexer
        property var buffer: []
        command: ["python3", Quickshell.shellPath("scripts/colors/tag_wallpaper_colors.py"), root.dir]
        stdout: SplitParser {
            onRead: line => {
                const p = line.split("\t")
                if (p.length < 2) return
                const path = p[0]
                indexer.buffer.push({ path: path, name: path.split("/").pop().replace(/\.[^.]+$/, ""), color: p[1].trim(), cs: (p[4] ?? p[1]).trim().split(","),
                    light: parseInt(p[2] ?? "50"), mtime: parseInt(p[3] ?? "0"), w: parseInt(p[5] ?? "0"), h: parseInt(p[6] ?? "0"), video: (p[7] ?? "").trim() === "video" })
            }
        }
        onExited: {
            root.loading = false
            // the same list again would only make an open picker build itself anew
            const now = JSON.stringify(indexer.buffer)
            if (now === JSON.stringify(root.items)) return
            root.items = indexer.buffer
            indexFile.setText(now)
        }
    }

    // The list as it was last time, so the picker has every slice the moment it opens.
    FileView {
        id: indexFile
        path: root.indexPath
        onLoaded: { try { if (root.items.length === 0) root.items = JSON.parse(indexFile.text()) } catch (e) {} }
    }
    Component.onCompleted: Qt.callLater(root.refresh)

    function save(): void { file.setText(JSON.stringify({ favourites: root.favourites, history: root.history, sort: root.sortMode })) }
    FileView {
        id: file
        path: root.stateFile
        onLoaded: {
            try {
                const d = JSON.parse(file.text())
                root.favourites = d.favourites ?? []
                root.history = d.history ?? []
                root.sortMode = d.sort ?? "colour"
            } catch (e) {}
            root.ready = true
        }
        onLoadFailed: root.ready = true
    }
}
