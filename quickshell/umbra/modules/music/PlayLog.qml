pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.music

// How often you play what. Spotify gives apps no counts, only the last 50 songs you played (on any device). Orbit asks
// for those now and then and keeps them in a small database on this computer (system/plays.py does the counting).
Singleton {
    id: root
    readonly property string db: MusicStore.home + "/plays.db"
    property var by: ({})                      // days -> the numbers
    property double pulledAt: 0
    property bool busy: false                  // reading a file
    readonly property var month: by[28] ?? null
    function run(what: string, arg: string, done: var): void { job.createObject(root, { what: what, arg: arg, done: done }) }
    Component { id: job
        Process {
            id: p
            property string what
            property string arg
            property var done
            running: true
            command: ["python3", "-I", Quickshell.shellPath("modules/music/system/plays.py"), root.db, what, arg]
            stdout: StdioCollector { onStreamFinished: { let j = null; try { j = JSON.parse(text) } catch (e) {} p.done(j ?? { error: "Counting did not work" }); p.destroy() } }
        }
    }
    function ask(days: int): void { root.run("stats", String(days), j => { if (j.error) return; const m = Object.assign({}, root.by); m[days] = j; root.by = m }) }
    function again(): void { for (const d of Object.keys(root.by)) root.ask(parseInt(d)) }

    // how often you played this song or artist, -1 when nothing is known
    function song(days: int, t: var): int { const s = root.by[days]; if (!s || !t) return -1; return Math.max(s.byUri[t.uri] ?? 0, s.byName[((t.name ?? "") + "|" + (t.artists?.[0]?.name ?? "")).toLowerCase()] ?? 0) }
    function artist(days: int, a: var): int { return root.by[days]?.byArtist[(a?.name ?? "").toLowerCase()] ?? (root.by[days] ? 0 : -1) }

    function pull(): void {
        if (!MusicApi.signedIn || MusicApi.limited || Date.now() - root.pulledAt < 240000) return
        root.pulledAt = Date.now()
        MusicApi.call("GET", "/me/player/recently-played?limit=50", null, (s, j) => {
            const rows = (s === 200 ? (j?.items ?? []) : []).filter(i => i?.track?.uri && i.played_at).map(i => [Math.floor(new Date(i.played_at).getTime() / 1000), i.track.uri, i.track.name ?? "", i.track.artists?.[0]?.name ?? "", i.track.album?.name ?? "", i.track.duration_ms ?? 0])
            if (rows.length > 0) root.run("add", JSON.stringify(rows), r => { if ((r.added ?? 0) > 0) root.again() })
        })
    }
    // 50 songs are more than two hours of music, so this misses nothing while the computer is on
    Timer { interval: 900000; running: MusicApi.signedIn; repeat: true; onTriggered: root.pull() }
    Timer { id: soon; interval: 9000; running: MusicApi.signedIn; onTriggered: root.pull() }
    Connections { target: MusicStore; function onTrackKeyChanged() { soon.restart() } }

    function addFile(): void { if (!chooser.running && !root.busy) chooser.running = true }
    Process {
        id: chooser
        command: ["zenity", "--file-selection", "--title=Add your Spotify history", "--filename=" + Quickshell.env("HOME") + "/Downloads/", "--file-filter=Spotify history | *.zip *.json"]
        stdout: StdioCollector { onStreamFinished: { const p = text.replace(/\n$/, ""); if (p.length > 0) root.take(p) } }
    }
    function take(path: string): void {
        root.busy = true
        root.run("import", path, r => {
            root.busy = false
            if (r.error) { MusicStore.tell(r.error); return }
            MusicStore.tell("Added " + root.count(r.added) + " plays, back to " + Qt.formatDate(new Date(r.from * 1000), "MMMM yyyy")); root.again()
        })
    }
    function count(n: real): string { return Number(n).toLocaleString(Qt.locale("en_US"), "f", 0) }
    function long(ms: real): string { const m = Math.round(ms / 60000); return m < 60 ? m + " min" : root.count(Math.floor(m / 60)) + " h" + (m < 6000 && m % 60 > 0 ? " " + (m % 60) + " min" : "") }
}
