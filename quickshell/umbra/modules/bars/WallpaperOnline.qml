pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// The picker's Online side: Wallhaven's safe pictures and Bing's picture of the day (scripts/wallpaper-online.py).
// It asks the web only when told to by an open picker, and keeps nothing but small previews.
Singleton {
    id: root

    readonly property string script: Quickshell.shellPath("scripts/wallpaper-online.py")
    property var list: []                  // [{ id, name, site, url, w, h, likes, have, file, cs, light }]
    property bool loading: false
    property string error: ""              // offline, busy or site
    property bool more: false              // there is another page
    property int page: 0
    property var wish: ({})
    property string seed: ""
    property string getting: ""            // the id that is being downloaded
    property int progress: 0
    signal got(path: string)
    // The sites' small pictures are only 300 px wide, so the one in the middle and those beside it are fetched whole.
    property var sharp: ({})               // id -> file
    property var near: []                  // the ones wanted, nearest first
    function look(items: var): void { root.near = items.filter(i => i.site === "Wallhaven"); rest.restart() }
    // The plugin loads them if it is built; the script does, more slowly, if it is not.
    property var plug: null
    readonly property int ahead: plug ? 4 : 2          // how many on each side are fetched whole
    Component.onCompleted: { const c = Qt.createComponent("WallpaperWebPlug.qml"); if (c.status === Component.Ready) root.plug = c.createObject(root) }
    Connections {
        target: root.plug
        function onSmallReady(id, file, light) { finder.seen[id] = { file: file, colours: [], light: light }; settle.restart() }
        function onSharpReady(id, file) { root.sharp = Object.assign({}, root.sharp, { [id]: file }) }
    }
    Timer {
        id: rest
        interval: root.plug ? 60 : 200     // not for those only passed by
        onTriggered: {
            const want = root.near.filter(i => !root.sharp[i.id])
            if (root.plug) { root.plug.look(want.map(i => ({ id: i.id, url: i.url }))); return }
            if (want.length === 0) return
            // what is under way may finish, unless the one in the middle is not among it
            if (sharpener.running) { if (want[0] === root.near[0] && !sharpener.ids.includes(want[0].id)) { sharpener.again = true; sharpener.running = false } return }
            const now = want.filter(i => !sharpener.failed[i.id])
            if (now.length === 0) return
            sharpener.ids = now.map(i => i.id)
            sharpener.command = ["python3", root.script, "sharp"].concat(...now.map(i => [i.id, i.url]))
            sharpener.running = true
        }
    }
    Process {
        id: sharpener
        property var ids: []
        property var failed: ({})          // not asked for over and over
        property bool again: false
        stdout: SplitParser { onRead: line => { try { const d = JSON.parse(line); root.sharp = Object.assign({}, root.sharp, { [d.sharp]: d.file }) } catch (e) {} } }
        onExited: { if (!again) for (const i of ids) if (!root.sharp[i]) failed[i] = true; again = false; if (root.near.length > 0) rest.restart() }
    }

    function search(q: string, colours: var, atleast: int, sort: string): void {
        root.wish = { q: q.trim(), colours: colours, atleast: atleast, sort: sort, bing: true }
        root.seed = Math.random().toString(36).slice(2, 8)
        root.list = []; root.page = 0; root.error = ""; root.more = false
        root.plug?.warm()
        root.ask()
    }
    function next(): void { if (!root.loading && root.more && root.list.length < 400) root.ask() }
    function again(): void { root.error = ""; root.ask() }
    function ask(): void {
        root.loading = true
        finder.wanted = true
        if (finder.running) finder.running = false; else finder.go()
    }
    function stop(): void {
        finder.wanted = false; finder.running = false; root.loading = false
        loader.running = false; root.getting = ""
        root.plug?.stop()
        root.near = []; rest.stop(); sharpener.failed = {}; sharpener.again = true; sharpener.running = false
    }
    function fetch(item: var): void {
        if (root.getting !== "") return
        root.getting = item.id; root.progress = 0
        loader.command = ["python3", root.script, "download", item.id, item.url]
        loader.running = true
    }

    Process {
        id: finder
        property bool wanted: false
        property var fresh: []
        property var seen: ({})
        function go(): void {
            wanted = false; fresh = []; if (root.page === 0) seen = {}
            command = ["python3", root.script, "search", JSON.stringify(Object.assign({ page: root.page + 1, seed: root.seed, bare: root.plug !== null }, root.wish))]
            running = true
        }
        stdout: SplitParser {
            onRead: line => {
                if (finder.wanted) return                      // an older question's answer
                let d; try { d = JSON.parse(line) } catch (e) { return }
                if (d.error) { root.error = d.error; root.loading = false }
                else if (d.preview) { finder.seen[d.preview] = d; settle.restart() }
                else if (d.end) {
                    root.loading = false
                    if (root.error !== "") return
                    root.page++; root.more = d.count > 0
                }
                else if (d.part) {
                    const have = new Set(root.list.map(i => i.id))
                    const fresh = finder.fresh.filter(i => !have.has(i.id))
                    root.list = root.list.concat(fresh)
                    root.plug?.small(fresh.map(i => ({ id: i.id, small: i.small })))
                    finder.fresh = []
                }
                else finder.fresh.push(Object.assign(d, { path: d.have || d.id, file: "", cs: [], light: 50, video: false }))
            }
        }
        onExited: { if (wanted) go(); else { root.loading = false; settle.restart() } }
    }
    // previews arrive one by one; the list changes for a handful at a time
    Timer {
        id: settle
        interval: 90
        onTriggered: root.list = root.list.map(i => { const p = finder.seen[i.id]; return p && i.file === "" ? Object.assign({}, i, { file: p.file, cs: p.colours, light: p.light }) : i })
    }
    Process {
        id: loader
        stdout: SplitParser {
            onRead: line => {
                let d; try { d = JSON.parse(line) } catch (e) { return }
                if (d.progress !== undefined) root.progress = d.progress
                else if (d.error) root.error = d.error
                else if (d.file && root.getting !== "") {
                    root.list = root.list.map(i => i.id === root.getting ? Object.assign({}, i, { have: d.file, path: d.file }) : i)
                    root.getting = ""
                    root.got(d.file)
                }
            }
        }
        onExited: root.getting = ""
    }
}
