pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.music.system

// Covers on disk. The first time a picture is asked for it is fetched once and kept in ~/.cache/umbra-covers; from then
// on it opens from the file at once, also after a restart, instead of being downloaded again for every view.
// `src(url)` gives the file when it is there and the web address while it is on its way.
Singleton {
    id: root

    readonly property string dir: Quickshell.env("HOME") + "/.cache/umbra-covers"
    property var have: ({})                  // key -> true once the file exists
    property int rev: 0                      // bumps when a download lands, so bindings ask again
    property var pending: ({})
    property var queue: []

    function keyOf(url: string): string {
        let h = 5381
        for (let i = 0; i < url.length; i++) h = ((h << 5) + h + url.charCodeAt(i)) | 0
        return (h >>> 0).toString(16)
    }
    function src(url: var): string {
        let u = String(url ?? "")
        void root.rev
        // Soloist names a picture as spotify:image:<id>; the web address is on Spotify's image host
        if (u.startsWith("spotify:image:")) u = "https://i.scdn.co/image/" + u.slice(14)
        // Spotify serves the same album cover at three sizes, named by a prefix on the id: 64 px (00004851), 300 px
        // (00001e02) and 640 px (0000b273). Always ask for the 640 one so covers stay sharp on a scaled screen.
        u = u.replace(/ab67616d0000(4851|1e02)/, "ab67616d0000b273")
        if (u.length === 0 || !/^https?:\/\//.test(u)) return u
        const k = root.keyOf(u)
        if (root.have[k]) return "file://" + root.dir + "/" + k + ".jpg"
        if (!root.pending[k]) { root.pending[k] = true; root.queue.push({ k: k, u: u }); pump.restart() }
        return u
    }

    Process { running: true; command: ["sh", "-c", "mkdir -p \"" + root.dir + "\"; find \"" + root.dir + "\" -type f -mtime +21 -delete; for f in \"" + root.dir + "\"/*.jpg; do [ \"$(head -c4 \"$f\" 2>/dev/null)\" = RIFF ] && magick \"$f\" -quality 88 \"$f.tmp.jpg\" && mv \"$f.tmp.jpg\" \"$f\"; done; ls \"" + root.dir + "\""]
        stdout: StdioCollector { onStreamFinished: {
            const h = {}
            for (const f of text.split("\n")) if (f.endsWith(".jpg")) h[f.slice(0, -4)] = true
            root.have = h; root.rev++
        } } }

    // four downloads at a time
    property int active: 0
    Timer { id: pump; interval: 40; onTriggered: root.next() }
    function next(): void {
        while (root.active < 4 && root.queue.length > 0) {
            const c = root.queue.shift()
            root.active++
            CoverFetch.fetch(root.dir + "/" + c.k + ".jpg", c.u, c.k)
        }
    }
    // A finished download makes every cover on screen ask again: done one by one, scrolling a big playlist re-ran
    // hundreds of bindings dozens of times in a row. Landings are gathered and announced together.
    Timer { id: bump; interval: 150; onTriggered: root.rev++ }
    Connections {
        target: CoverFetch
        function onDone(key, ok) {
            root.active = Math.max(0, root.active - 1)
            if (ok) { root.have[key] = true; if (!bump.running) bump.start() }      // in place: only the batched rev bump wakes bindings
            delete root.pending[key]
            pump.restart()
        }
    }
}
