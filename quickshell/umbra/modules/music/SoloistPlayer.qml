pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common

// Orbit's own player: Spotify's headless client "Soloist" runs as a small background process and shows up as a
// Spotify Connect device called "Orbit". The shell talks to it over a local WebSocket (scripts/music/wsbridge.py),
// so playback needs no Spotify app, no Web API polling, and almost no memory.
Singleton {
    id: root

    readonly property bool wanted: (Config.options?.music?.engine ?? "app") === "soloist" && (Config.options?.music?.on ?? true)
    readonly property string dir: Quickshell.env("HOME") + "/.local/share/umbra-soloist"
    property bool installed: false
    property bool hasKey: false
    property bool connected: false          // the websocket is up
    property bool loggedIn: false           // the device has been paired with the account
    property bool active: false             // Orbit is the account's current player; false while the Spotify app or another device holds playback
    property string note: ""

    // ---- what is playing, in the shape the Web API uses, so the rest of the window does not care where it came from
    property string status: "idle"
    property var item: null
    property var contextEntity: null
    property real posMs: 0
    property real posAt: 0
    property real speed: 0
    property int volume: 60
    property bool shuffle: false
    property string repeat: "off"
    property var shape: null
    property var upcoming: []               // the next songs, for looking their lyrics up early
    function rebuild(): void {
        const it = root.item
        const dec = it?.decorations
        const covers = dec?.visual_identity?.cover ?? []
        const big = covers.find(c => c.size === "xlarge") ?? covers.find(c => c.size === "large") ?? covers[covers.length - 1]
        const uri = it?.uri ?? ""
        root.shape = it ? {
            is_playing: root.status === "playing" || root.status === "buffering",
            progress_ms: root.posMs + (root.speed > 0 ? (Date.now() - root.posAt) * root.speed : 0),
            shuffle_state: root.shuffle, repeat_state: root.repeat,
            context: root.contextEntity?.uri ? { uri: root.contextEntity.uri } : null,
            device: { name: "Orbit", volume_percent: root.volume },
            item: {
                id: uri.split(":")[2] ?? "", uri: uri, type: it.entity_type ?? "track", name: dec?.identity?.name ?? "",
                duration_ms: dec?.playback?.duration_ms ?? 0,
                artists: (dec?.creators ?? []).map(c => { const e = c?.entity ?? c; return { name: e?.decorations?.identity?.name ?? "", id: (e?.uri ?? "").split(":")[2] ?? "", uri: e?.uri ?? "" } }),
                album: { name: dec?.parent?.entity?.decorations?.identity?.name ?? "", id: (dec?.parent?.entity?.uri ?? "").split(":")[2] ?? "", images: covers.length > 0 ? [{ url: big?.url ?? "" }] : [] }
            }
        } : null
    }

    // a Soloist item in the shape the Web API uses for tracks
    function asTrack(i: var): var {
        const d = i?.decorations; const covers = d?.visual_identity?.cover ?? []
        return { uri: i?.uri ?? "", id: (i?.uri ?? "").split(":")[2] ?? "", name: d?.identity?.name ?? "", duration_ms: d?.playback?.duration_ms ?? 0,
            artists: (d?.creators ?? []).map(c => ({ name: (c?.entity ?? c)?.decorations?.identity?.name ?? "" })),
            album: { name: d?.parent?.entity?.decorations?.identity?.name ?? "", images: covers.length > 0 ? [{ url: covers[covers.length - 1].url }] : [] } }
    }

    Process { running: true; command: ["sh", "-c", "PATH=\"$HOME/.local/bin:$PATH\"; command -v soloist >/dev/null && echo y"]; stdout: StdioCollector { onStreamFinished: root.installed = text.trim() === "y" } }
    Process { running: true; command: ["sh", "-c", "test -s \"$HOME/.config/soloist/api-key\" && echo y"]; stdout: StdioCollector { onStreamFinished: root.hasKey = text.trim() === "y" } }

    Connections { target: MusicStore; function onActiveChanged() { if (MusicStore.active && root.wanted) root.start() } }
    // the checks for the binary and the key finish a moment after startup: start then if the window is already open
    onInstalledChanged: { if (root.wanted && MusicStore.active) root.start(); else root.attachIfRunning() }
    onHasKeyChanged: { if (root.wanted && MusicStore.active) root.start(); else root.attachIfRunning() }
    onWantedChanged: { if (root.wanted && MusicStore.active) root.start(); else root.attachIfRunning() }

    // A Soloist that is already running (it outlives a shell reload) is picked up at once, so the bar follows what plays
    // even when the Orbit window has not been opened.
    Process {
        id: attach
        command: ["sh", "-c", "pgrep -x soloist >/dev/null && echo y"]
        stdout: StdioCollector { onStreamFinished: if (text.trim() === "y" && root.wanted) root.start() }
    }
    function attachIfRunning(): void { if (root.wanted && root.installed && root.hasKey && !daemon.running) attach.running = true }

    // ---- the daemon
    Process {
        id: daemon
        stderr: SplitParser { onRead: line => { if (/expired/i.test(line)) root.note = "The Soloist build has expired: download a newer one"; root.audioLine(line) } }
        stdout: SplitParser { onRead: line => root.audioLine(line) }
        onExited: code => { root.connected = false; root.loggedIn = false; if (code === 10) root.note = "The Soloist build has expired: download a newer one" }
    }
    Process {
        id: bridge
        stdinEnabled: true
        stdout: SplitParser { onRead: line => root.onMessage(line) }
        onRunningChanged: if (!running) { root.connected = false; root.loggedIn = false }
    }
    function start(): void {
        if (!root.installed || !root.hasKey) { root.note = !root.installed ? "Soloist is not installed" : "Soloist needs its API key in ~/.config/soloist/api-key"; return }
        if (daemon.running) return
        root.note = ""
        // a Soloist left over from before a shell reload keeps running: reuse it instead of fighting it for the data directory
        daemon.command = ["sh", "-c", "PATH=\"$HOME/.local/bin:$PATH\"; D=\"" + root.dir + "\"; mkdir -p \"$D\"; if pgrep -x soloist >/dev/null && [ -s \"$D/ws.port\" ]; then exec sleep 2147483647; fi; rm -f \"$D/ws.port\"; exec soloist -n Orbit -k \"$(cat \"$HOME/.config/soloist/api-key\")\" -D \"$D\" --ws 127.0.0.1:0 -i 60"]
        daemon.running = true
        bridgeStart.restart()
    }
    function stop(): void { bridge.running = false; daemon.running = false; Quickshell.execDetached(["pkill", "-x", "soloist"]) }
    Timer { id: bridgeStart; interval: 1200
        onTriggered: { bridge.command = ["python3", "-I", Quickshell.shellPath("scripts/music/wsbridge.py"), root.dir + "/ws.port"]; bridge.running = true } }

    // After sleep Soloist has lost its Spotify session and the bridge sits on a dead connection: when the clock jumps,
    // the daemon and the bridge are restarted, so Orbit plays again without a click on anything.
    Timer {
        id: wakeWatch
        interval: 4000; repeat: true
        running: root.wanted && (daemon.running || bridge.running)
        property double last: Date.now()
        onTriggered: {
            const now = Date.now()
            if (now - last > 20000) root.recover()
            last = now
        }
    }
    // Soloist can be running but logged out of Spotify (nothing plays and nothing says why). Restart it, at most twice,
    // then leave the "pick Orbit in the Spotify app" note for the person.
    property int loginTries: 0
    onLoggedInChanged: { if (loggedIn) loginTries = 0; if (loggedIn && root.resumeAfter) resumeWait.restart() }
    Timer { interval: 12000; running: root.wanted && root.connected && !root.loggedIn
        onTriggered: if (root.loginTries < 2) { root.loginTries++; root.recover() } }
    function recover(): void {
        root.giveBack()
        root.note = ""
        root.connected = false; root.loggedIn = false
        root.stop()
        recoverStart.restart()
    }
    Timer { id: recoverStart; interval: 1800; onTriggered: if (root.wanted) root.start() }

    // Plugging in or unplugging headphones (or any change of the output) takes the sound device Soloist opened
    // away, and it goes on "playing" into nothing. When it says so, it's restarted on the new output and the song carries
    // on from where it was.
    property var resumeAfter: null
    function audioLine(line: string): void {
        if (!/alsa.*(error|no such device)|audio device (was )?(lost|removed|changed)/i.test(line)) return
        if (root.resumeAfter) return
        root.resumeAfter = { uri: root.item?.uri ?? "", pos: root.nowMs(), playing: root.status === "playing" }
        console.log("[audio] the output device changed: restarting Soloist on the new one")
        root.giveBack()
        root.recover()
    }
    Timer { id: resumeWait; interval: 1200
        onTriggered: {
            const r = root.resumeAfter; root.resumeAfter = null
            if (!r || r.uri === "") return
            root.wantUri = r.uri; root.ask(r.uri)
            root.send({ command: "activate" }); root.send({ command: "play", uri: r.uri })
            resumeSeek.pos = r.pos; resumeSeek.playing = r.playing; resumeSeek.restart()
        } }
    Timer { id: resumeSeek; interval: 900; property real pos: 0; property bool playing: true
        onTriggered: { if (pos > 2000) root.seek(pos); if (!playing) root.send({ command: "pause" }) } }

    property double cmdAt: 0
    property string cmdName: ""
    signal sent(var obj)
    function send(obj: var): void {
        root.sent(obj)
        if (obj.command === "play" || obj.command === "pause" || obj.command === "skip_next" || obj.command === "skip_prev") { root.cmdAt = Date.now(); root.cmdName = obj.command }
        if (bridge.running) bridge.write(JSON.stringify(Object.assign({ type: "command" }, obj)) + "\n")
    }

    function onMessage(line: string): void {
        let m; try { m = JSON.parse(line) } catch (e) { return }
        root.connected = true
        if (root.cmdAt > 0 && (m.type === "playback_changed" || m.type === "track_changed" || m.type === "playback_state")) {
            console.log("[perf] soloist " + root.cmdName + " -> " + m.type + " after " + (Date.now() - root.cmdAt) + " ms"); root.cmdAt = 0
        }
        switch (m.type) {
        case "auth_state":
            root.loggedIn = m.logged_in === true
            root.active = m.is_active === true
            if (root.loggedIn) root.note = ""
            else root.note = "Pick \"Orbit\" in the Spotify app's device list once to connect it"
            break
        case "playback_state":
            root.status = m.status ?? "idle"
            // keep the song when a state message has no item; only a real stop clears it
            if (root.hush) break
            if (m.item) root.takeBack(m.item.uri ?? "")
            if (m.item) root.item = m.item; else if (root.status === "idle" || root.status === "stopped") root.item = null
            root.contextEntity = m.context ?? root.contextEntity
            root.volume = m.volume ?? root.volume
            if (!root.ownFeed) { root.shuffle = m.options?.shuffle ?? false; root.repeat = m.options?.repeat ?? "off" }
            root.anchor(m.position); root.rebuild(); break
        case "track_changed":
            if (m.item) root.heardItem = m.item
            if (root.hush) {
                const u = m.item?.uri ?? ""
                // a leftover (or a song Previous should not stop on) going past: note it, show nothing
                // (asked for a whole album or playlist: no song uri to wait for, so the first song after the skipping is it)
                const early = root.draining || root.afterDrain !== null || Date.now() - root.drainDoneAt < 150
                const leftover = root.backing ? root.skipped[u] === true : (root.wantUri !== "" ? u !== root.wantUri : early)
                if (u === "" || leftover) {
                    if (u !== "") { const k = root.skipped; k[u] = true; root.skipped = k }
                    if (root.backing && root.skipped[u] && root.backTries-- > 0) { root.send({ command: "skip_prev" }); hushEnd.restart() }
                    break
                }
                root.hush = false; hushEnd.stop(); root.backing = false
            } else if (root.backing) {
                const u2 = m.item?.uri ?? ""
                if (root.skipped[u2] && root.backTries-- > 0) { root.hushOn(); root.send({ command: "skip_prev" }); break }
                root.backing = false
            }
            if (Date.now() - root.lastSeek < 5000) console.log("[soloist] song changed " + (Date.now() - root.lastSeek) + " ms after a seek (last command: " + root.cmdName + ")")
            { const hu = m.item?.uri ?? ""; if (hu !== "" && root.hist[root.hist.length - 1] !== hu) root.hist = root.hist.concat([hu]).slice(-200) }
            root.nearEnd = root.songMs > 0 && root.songMs - root.nowMs() < 20000      // (read before the clock restarts)
            if ((m.item?.uri ?? "") !== (root.item?.uri ?? "")) { root.posMs = 0; root.posAt = Date.now() }
            {   // Spotify slipped in a song that isn't in your list (autoplay after the "context" Orbit gave it, which is
                // one song, or its recommendations): only when a song ran out or Orbit skipped, never when you picked
                // something elsewhere (the Spotify app on your phone). Then the list goes on, or playback stops at its end.
                const iu = m.item?.uri ?? "", was = root.item?.uri ?? ""
                const endedOrSkipped = root.nearEnd || Date.now() - root.skipSentAt < 3000
                let known = iu === "" || iu === was || iu === root.wantUri || iu === root.fedUri || root.drops[iu] || Date.now() - (root.expect[iu] ?? 0) < 8000 || root.userSent[iu] || (root.hist.indexOf(iu) >= 0 && root.hist.indexOf(iu) < root.hist.length - 1) || (root.listAll.indexOf(iu) >= 0 && root.backing)
                // a pick Orbit left room for (suggested songs on), or the end of the list with autoplay on: keep it
                if (root.ownFeed && !known && endedOrSkipped && (root.letPick || (MusicStore.autoplay && root.pending.length === 0 && root.userQ.length === 0 && root.fwd.length === 0))) {
                    console.log("[queue] a song suggested by Spotify: keeping it")
                    const sg = root.suggested; sg[iu] = true; root.suggested = sg
                    root.letPick = false; root.sinceSuggest = 0
                    known = true
                } else if (root.ownFeed && !known && endedOrSkipped) {
                    console.log("[queue] Spotify slipped in a song that isn't in your list: skipping it")
                    if (root.hist[root.hist.length - 1] === iu) root.hist = root.hist.slice(0, -1)      // never heard: Previous won't go back to it
                    root.hushOn()
                    const n = root.takeNext()
                    if (n) { root.wantUri = n; root.jump(n) } else root.endOfList(was)
                    break
                }
                // picked elsewhere (the Spotify app on your phone) shows as a new "context" Orbit didn't ask for; anything
                // else unexpected mid-song just plays, and Orbit's list carries on after it
                const foreign = Date.now() - root.ctxAt < 4000 && root.ctxUri !== "" && !(Date.now() - (root.expect[root.ctxUri] ?? 0) < 8000) && root.ctxUri !== iu
                if (root.ownFeed && !known && !endedOrSkipped && foreign) {
                    console.log("[queue] a song was picked outside Orbit: following it, Orbit's list stops")
                    root.ownFeed = false; root.pending = []; root.listAll = []
                }
                if (iu !== was && iu !== "" && !root.suggested[iu]) root.sinceSuggest++
                {   // songs asked for stay expected a few seconds (skipping fast: their changes arrive one after another)
                    const e = root.expect, now = Date.now(); for (const k in e) if (now - e[k] > 8000) delete e[k]; root.expect = e }
                root.changedAt = Date.now()
            }
            root.wantUri = ""
            {   // the song handed over ahead has come; one that stopped being next is stepped past (unseen)
                const tu = m.item?.uri ?? ""
                if (tu !== "" && tu === root.fedUri) root.fedUri = ""
                if (tu !== "" && root.drops[tu]) {
                    const d = root.drops; delete d[tu]; root.drops = d
                    console.log("[queue] stepping past a song that is no longer next")
                    root.hushOn()
                    if (root.fedUri !== "") { root.wantUri = root.fedUri; root.send({ command: "skip_next" }) }
                    else { const n = root.takeNext(); if (n) { root.wantUri = n; root.jump(n) } else if (MusicStore.autoplay) { root.skipSentAt = Date.now(); root.send({ command: "skip_next" }) } else root.endOfList(root.listAll[root.listAll.length - 1] ?? "") }
                    break
                }
            }
            if ((m.item?.uri ?? "") !== "" && m.item.uri === root.stopOn) { root.stopOn = ""; root.pause(); root.seek(0) }
            root.started(); root.item = m.item ?? null; root.rebuild(); root.send({ command: "get_queue", limit: 5 }); break
        case "queue_changed": {
            const up = m.upcoming ?? []
            root.upcoming = up.map(e => e.item).filter(i => i)
            root.queueFirst = up.length > 0 ? (up[0].source ?? "") : ""
            if (root.draining) {
                root.carry = up.filter(e => e.source === "queue" && root.userSent[e.item?.uri ?? ""]).map(e => e.item.uri)
                root.onDrainQueue(up.filter(e => e.source === "queue").length)
            }
            break }
        case "playback_changed": if (root.hush) break; root.status = m.status ?? root.status; if (root.status === "playing") root.started(); root.anchor(null); root.rebuild()
            // the song ran out with nothing handed over (Orbit was busy): the list goes on from here
            if (root.ownFeed && root.fedUri === "" && (root.status === "stopped" || root.status === "idle")) { root.letPick = false; const n = root.takeNext(); if (n) { console.log("[queue] Soloist stopped: playing on"); root.jump(n) } }
            break
        case "context_changed": root.contextEntity = m.context ?? null; root.ctxUri = m.context?.uri ?? ""; root.ctxAt = Date.now(); root.rebuild(); break
        case "device_changed": root.active = m.is_active === true; break
        case "volume_changed": if (root.hush || root.draining) break; root.volume = m.volume ?? root.volume; root.rebuild(); break
        case "options_changed": if (!root.ownFeed) { root.shuffle = m.options?.shuffle ?? root.shuffle; root.repeat = m.options?.repeat ?? root.repeat } root.rebuild(); break
        case "position_sync": root.anchor(m.position); root.rebuild(); break
        case "error": root.note = m.message ?? ""; break
        }
    }
    function anchor(p: var): void {
        // a position Soloist sent before it handled a seek arrives late: believing it threw the lyrics back to the old line
        if (p && Date.now() - root.lastSeek < 1500 && Math.abs((p.position_ms ?? 0) - root.seekTarget) > 1500) {
            console.log("[seek] ignored a stale position (" + Math.round((p.position_ms ?? 0) / 1000) + " s, asked for " + Math.round(root.seekTarget / 1000) + " s)")
            return
        }
        if (p) { root.posMs = p.position_ms ?? 0; root.posAt = p.timestamp_ms ?? Date.now(); root.speed = p.speed ?? (root.status === "playing" ? 1 : 0) }
        else { root.posMs = root.nowMs(); root.posAt = Date.now(); root.speed = root.status === "playing" ? 1 : 0 }
    }

    // ---- control
    function ready(done: var): void {
        root.start()
        let tries = 0
        const poll = () => {
            if (root.loggedIn) { done(); return }
            if (!root.installed || !root.hasKey) { done(); return }
            if (++tries < 40) readyTimer.restart(); else done()
        }
        readyTimer.callback = poll
        poll()
    }
    Timer { id: readyTimer; interval: 400; property var callback: null; onTriggered: if (callback) callback() }
    // ---- Soloist keeps its own queue between plays, so songs queued by an earlier click came out before whatever you picked
    // next (the same few songs over and over). Before a new play the leftovers are skipped through silently, then it plays.
    property string queueFirst: ""            // where the first upcoming song comes from: "queue" means leftovers are waiting
    property bool draining: false
    property var afterDrain: null
    property int drainLeft: 0
    property real savedVol: 60
    // While leftovers are skipped through (muted), the window ignores what Soloist reports: otherwise the volume showed 0
    // and the leftover songs flashed past in the bar, the backdrop and the lyrics. It ends when the song asked for
    // arrives, or after 3 s at most.
    property bool hush: false
    property string wantUri: ""
    property double drainDoneAt: 0
    property var skipped: ({})          // uris skipped through this way, so Previous never lands on them
    // the song Orbit waited for never came (Soloist went somewhere else): stop waiting and show what is really playing
    Timer { id: hushEnd; interval: 3000
        onTriggered: {
            root.hush = false; root.wantUri = ""; root.backing = false
            const h = root.heardItem
            if (h && h.uri && h.uri !== (root.item?.uri ?? "")) { console.log("[soloist] showing the song really playing after a skip that went elsewhere"); root.item = h; root.posMs = 0; root.posAt = Date.now(); root.rebuild() }
            root.send({ command: "get_state" })
        } }
    property var heardItem: null       // the last song Soloist said it started, even while Orbit was not listening
    function hushOn(): void { root.hush = true; hushEnd.restart() }
    function cleanThen(fn0: var, feed: bool): void {
        queueTimer.stop(); queueTimer.rest = []; root.pending = []; root.listAll = []
        // the one song already handed to Soloist for the old list is stepped past when it comes (no skipping through
        // Soloist's queue first: that went by a queue report that could be out of date, and skipped the new song)
        if (root.fedUri) { const d = root.drops; d[root.fedUri] = true; root.drops = d }
        root.fedUri = ""; root.carry = []
        // your queue survives a new play (like Spotify): kept here, or picked out of Soloist's leftovers by the drain
        const keep = root.userQ.slice(); root.userQ = []
        const fn = () => {
            root.ownFeed = feed
            fn0()
            const k = keep.concat(root.carry); root.carry = []; root.userSent = ({})
            for (const u of k) root.enqueue(u)
        }
        fn(); return
        root.afterDrain = fn; root.draining = true; root.savedVol = root.volume; root.hushOn()
        root.send({ command: "set_volume", volume: 0 })
        root.send({ command: "get_queue", limit: 60 })
        drainGiveUp.restart()
    }
    function onDrainQueue(n: int): void {
        drainGiveUp.stop(); root.draining = false
        if (n <= 0) { root.finishDrain(); return }
        root.drainLeft = n; drainTick.restart()
    }
    function finishDrain(): void {
        root.drainDoneAt = Date.now()
        root.volume = Math.round(root.savedVol)
        root.queueFirst = ""
        const f = root.afterDrain; root.afterDrain = null
        root.send({ command: "set_volume", volume: Math.round(root.savedVol) })
        if (f) f()
    }
    Timer { id: drainTick; interval: 80; repeat: true
        onTriggered: { if (root.drainLeft <= 0) { stop(); root.finishDrain(); return } console.log("[skip] leftover " + root.drainLeft + " (clearing old queue)"); root.send({ command: "skip_next" }); root.drainLeft-- } }
    Timer { id: drainGiveUp; interval: 900; onTriggered: { root.draining = false; root.finishDrain() } }

    function play(uri: string): void { root.back = null; root.fwd = []; root.wantUri = uri.startsWith("spotify:track:") ? uri : ""; root.cleanThen(() => { root.send({ command: "activate" }); root.send({ command: "play", uri: uri }) }, false) }
    // a list from a page: all of it, starting at `start` (a playlist from its 5th song still has songs 1-4 for repeat,
    // and shuffle mixes the whole list, like Spotify)
    function playMany(uris: var, start: int): void {
        if (uris.length === 0) return
        start = Math.max(0, Math.min(uris.length - 1, start ?? 0))
        root.back = null; root.fwd = []
        root.wantUri = uris[start]
        root.cleanThen(() => root.playManyNow(uris, start), true)
    }
    function shuffled(a: var): var { const r = a.slice(); for (let i = r.length - 1; i > 0; i--) { const j = Math.floor(Math.random() * (i + 1)); const t = r[i]; r[i] = r[j]; r[j] = t } return r }
    function playManyNow(uris: var, start: int): void {
        // Soloist only ever gets one song at a time, so its own shuffle / repeat-the-"context" would act on that one song
        // (repeat replayed it forever, shuffle let Spotify add songs of its own): both off there, Orbit does them
        root.send({ command: "set_shuffle", enabled: false }); root.send({ command: "set_repeat_context", enabled: false })
        root.send({ command: "set_repeat_track", enabled: root.repeat === "track" })
        const first = uris[start]
        root.listAll = uris.slice()
        root.pending = root.shuffle ? root.shuffled(uris.filter((u, k) => k !== start)) : uris.slice(start + 1)
        root.wantUri = first; root.ask(first); root.changedAt = Date.now()
        root.send({ command: "activate" }); root.send({ command: "play", uri: first })
    }
    property var pending: []

    // ---- the list survives a restart. Soloist only knows the song it plays and the next one, so what comes after is kept
    // in a small file and picked up again: when Orbit finds the song still playing, or when you press play on it.
    property var back: null            // the list from before the restart, until it is used or something else is played
    function kept(): var {
        const f = MusicStore.fromItem, i = f?.item
        return { uri: root.item?.uri ?? "", list: root.listAll, pending: root.pending, queue: root.userQ, fwd: root.fwd, fed: root.fedUri, fedFrom: root.fedFrom, hist: root.hist.slice(-50),
            shuffle: root.shuffle, repeat: root.repeat, ends: Date.now() + Math.max(0, root.songMs - root.nowMs()), playing: root.status === "playing",
            names: root.nextUris.slice(0, 40).map(u => MusicStore.known[u]).filter(t => t).map(t => ({ uri: t.uri, id: t.id, name: t.name, duration_ms: t.duration_ms, artists: (t.artists ?? []).map(a => ({ id: a.id, uri: a.uri, name: a.name })), album: { id: t.album?.id, uri: t.album?.uri, name: t.album?.name, images: t.album?.images ?? [] } })),
            fromUri: MusicStore.fromUri, from: f ? { kind: f.kind, item: i ? { id: i.id, uri: i.uri, name: i.name, images: i.images ?? [], owner: i.owner, artists: i.artists } : null } : null }
    }
    readonly property var keepWhen: [item, listAll, pending, userQ, fwd, fedUri, ownFeed, shuffle, repeat, MusicStore.fromItem, status]
    onKeepWhenChanged: if (root.item && !root.back) keepSoon.restart()
    Timer { id: keepSoon; interval: 300; onTriggered: if (root.item && !root.back) keepFile.setText(root.ownFeed ? JSON.stringify(root.kept()) : "{}") }
    FileView { id: keepFile; path: Quickshell.env("HOME") + "/.local/state/umbra-music/playing.json"; printErrors: false; blockLoading: true }
    Component.onCompleted: { try { const b = JSON.parse(keepFile.text()); if (b?.uri && b.list?.length > 0) root.back = b } catch (e) {} }
    function restore(b: var): void {
        root.back = null
        root.listAll = b.list; root.pending = b.pending ?? []; root.userQ = b.queue ?? []; root.fwd = b.fwd ?? []; root.hist = b.hist ?? []
        root.fedUri = b.fed ?? ""; root.fedFrom = b.fedFrom ?? ""; root.shuffle = b.shuffle === true; root.repeat = b.repeat ?? "off"
        root.ownFeed = true
        MusicStore.fromUri = b.fromUri ?? ""; if (b.from) MusicStore.fromItem = b.from
        MusicStore.know(b.names ?? [])
        if (MusicStore.fromUri !== "") MusicStore.tracksOf(MusicStore.fromUri, () => {})          // the names of the rest
        root.send({ command: "set_repeat_context", enabled: false }); root.send({ command: "set_repeat_track", enabled: root.repeat === "track" })
    }
    // Soloist went on playing `uri` while Orbit was away
    function takeBack(uri: string): void {
        const b = root.back
        if (!b || root.ownFeed || uri === "") return
        if (uri !== b.uri) {
            const at = (b.pending ?? []).indexOf(uri)
            if (uri === b.fed) b.fed = ""
            else if (at >= 0) { b.pending = b.pending.slice(at + 1); b.fed = "" }
            // the song ran out in the meantime and Spotify put on one of its own: the list goes on after it. Anything else
            // was picked somewhere else, on your phone for example, and is left alone.
            else if (b.playing && Date.now() > b.ends - 2000 && Date.now() < b.ends + 600000) b.fed = ""
            else { root.back = null; return }
        }
        console.log("[queue] the list from before the restart goes on")
        root.restore(b)
    }
    // Soloist was restarted: what it had been given is gone, so it is next again
    function giveBack(): void { const u = root.fedUri; if (!u) return; root.unfeed(); const d = root.drops; delete d[u]; root.drops = d }
    // play on the song from last time: with its list, if that is known
    function playAgain(uri: string): void {
        if (!root.ownFeed && root.back) { uri = root.back.uri; root.restore(root.back) }
        if (!root.ownFeed) { root.play(uri); return }
        root.giveBack()
        root.wantUri = uri; root.jump(uri)
    }
    // ---- the queue. Orbit keeps it: Soloist can add a song at the end of its queue but never take one out or move one,
    // so whatever went in first came out first. Songs you queue went behind five already handed-over songs of the list,
    // and clicking a song in "Playing next" threw the rest away. Now Soloist only ever holds the one next song, handed
    // over near the end of the one playing, and Orbit decides which: songs you went back from, then your queue, then
    // the list.
    property var userQ: []             // songs you queued (uris)
    property bool ownFeed: false       // playing a list Orbit feeds (songs of a page), not a Spotify playlist / album
    property var listAll: []           // that list, for repeat
    property string fedUri: ""         // the one song already handed to Soloist, "" when none
    property string fedFrom: ""        // where it came from: "fwd" | "user" | "list"
    property var drops: ({})           // handed-over songs that are no longer next: stepped past when they come
    property var userSent: ({})        // queued straight into Soloist (while it plays a Spotify playlist / album)
    property var carry: []
    function enqueue(uri: string): void {
        if (!uri) return
        { const qe = root.queuedEver; qe[uri] = true; root.queuedEver = qe }
        if (root.ownFeed) { root.userQ = root.userQ.concat([uri]); return }
        // a Spotify playlist / album plays in Soloist itself, which already puts queued songs before the rest of it
        const s = root.userSent; s[uri] = true; root.userSent = s
        root.send({ command: "add_to_queue", uri: uri })
        root.send({ command: "get_queue", limit: 30 })
    }
    function takeNext(): string {
        if (root.fwd.length > 0) { const f = root.fwd.slice(); const u = f.pop(); root.fwd = f; root.fedFrom = "fwd"; return u }
        if (root.userQ.length > 0) { const u = root.userQ[0]; root.userQ = root.userQ.slice(1); root.fedFrom = "user"; return u }
        if (root.pending.length === 0 && root.repeat === "context" && root.listAll.length > 0) root.pending = root.shuffle ? root.shuffled(root.listAll) : root.listAll.slice()
        if (root.pending.length > 0) { const u = root.pending[0]; root.pending = root.pending.slice(1); root.fedFrom = "list"; return u }
        return ""
    }
    function feedOne(): void {
        const u = root.takeNext(); if (!u) return
        root.fedUri = u; root.ask(u)
        console.log("[queue] next up handed to Soloist (" + root.fedFrom + ")")
        root.send({ command: "add_to_queue", uri: u })
    }
    // the handed-over song is not next any more (Previous, a jump): back to where it came from, stepped past when it comes
    function unfeed(): void {
        const u = root.fedUri; if (!u) return
        root.fedUri = ""
        const d = root.drops; d[u] = true; root.drops = d
        if (root.fedFrom === "user") root.userQ = [u].concat(root.userQ)
        else if (root.fedFrom === "list") root.pending = [u].concat(root.pending)
        else root.fwd = root.fwd.concat([u])
    }
    readonly property real songMs: root.item?.decorations?.playback?.duration_ms ?? 0
    Timer { id: feedWatch; interval: 500; repeat: true
        running: root.fedUri === "" && root.status === "playing" && root.repeat !== "track" && (root.ownFeed ? (root.fwd.length + root.userQ.length + root.pending.length + root.listAll.length) > 0 : false)
        onTriggered: {
            if (root.hush || root.wantUri !== "" || Date.now() - root.changedAt < 1500 || !(root.songMs > 0 && root.songMs - root.nowMs() < 15000)) return
            // suggested songs on: after every third song of the list (none of yours queued), hand over nothing, so
            // Spotify plays one it picks to go with this one; Orbit's list goes on after it
            if (MusicStore.suggest && root.sinceSuggest >= 3 && root.fwd.length === 0 && root.userQ.length === 0 && root.pending.length > 0) { root.letPick = true; return }
            root.feedOne()
        } }
    property bool letPick: false       // room left for one Spotify pick at the end of this song
    property int sinceSuggest: 0
    property var suggested: ({})       // songs Spotify picked (shown with ✦)
    // "Playing next", as tracks: in order
    readonly property var nextUris: root.ownFeed ? (root.fedUri ? [root.fedUri] : []).concat(root.fwd.slice().reverse(), root.userQ, root.pending.slice(0, 40)) : []
    readonly property int nextUserCount: root.ownFeed ? (root.fedUri && root.fedFrom !== "list" ? 1 : 0) + root.fwd.length + root.userQ.length : 0
    readonly property var nextTracks: {
        if (!root.ownFeed) return root.upcoming.map(i => root.asTrack(i)).filter(t => t)
        MusicStore.knownRev
        const fromSoloist = {}; for (const i of root.upcoming) fromSoloist[i?.uri ?? ""] = i
        return root.nextUris.map(u => MusicStore.known[u] ?? (fromSoloist[u] ? root.asTrack(fromSoloist[u]) : { uri: u, id: u.split(":")[2] ?? "", name: "", artists: [], album: { images: [] } }))
    }
    // where entry `index` of "Playing next" lives: { seg: "fed" | "fwd" | "user" | "list", at } (fwd counted newest first)
    function locate(index: int): var {
        let i = index
        if (root.fedUri) { if (i === 0) return { seg: "fed", at: 0 }; i -= 1 }
        if (i < root.fwd.length) return { seg: "fwd", at: i }; i -= root.fwd.length
        if (i < root.userQ.length) return { seg: "user", at: i }; i -= root.userQ.length
        if (i < root.pending.length) return { seg: "list", at: i }
        return null
    }
    // the handed-over song goes back to the front of its own part: entries of that part move one down
    function unfeedFor(p: var): var {
        if (!root.fedUri) return p
        const from = root.fedFrom; root.unfeed()
        if (p && p.seg === from) p.at += 1
        return p
    }
    // a song in "Playing next" clicked: it plays now; what was before it is skipped, the rest stays
    function playFromNext(index: int): void {
        if (!root.ownFeed) {
            const t = root.nextTracks[index]; if (!t) return
            if (index === 0) { root.next(); return }
            root.play(t.uri); return
        }
        let p = root.locate(index); if (!p) return
        if (p.seg === "fed") { root.fwd = []; root.send({ command: "skip_next" }); return }
        p = root.unfeedFor(p)
        let u = ""
        if (p.seg === "fwd") { const fw = root.fwd.slice().reverse(); u = fw[p.at]; root.fwd = fw.slice(p.at + 1).reverse() }
        else if (p.seg === "user") { u = root.userQ[p.at]; root.fwd = []; root.userQ = root.userQ.slice(p.at + 1) }
        else { u = root.pending[p.at]; root.fwd = []; root.pending = root.pending.slice(p.at + 1) }       // your queue stays: it plays after this one
        if (u) root.jump(u)
    }
    function removeFromNext(index: int): void {
        if (!root.ownFeed) return
        let p = root.locate(index); if (!p) return
        if (p.seg === "fed") { const from = root.fedFrom; root.unfeed(); p = { seg: from, at: 0 } }
        else p = root.unfeedFor(p)
        if (p.seg === "fwd") { const fw = root.fwd.slice().reverse(); fw.splice(p.at, 1); root.fwd = fw.reverse() }
        else if (p.seg === "user") { const q = root.userQ.slice(); q.splice(p.at, 1); root.userQ = q }
        else { const l = root.pending.slice(); l.splice(p.at, 1); root.pending = l }
    }
    function clearQueue(): void { if (root.fedUri && root.fedFrom !== "list") root.unfeed(); root.userQ = []; root.fwd = [] }
    signal started()                  // a song is playing: the spinner on the play button can stop
    // the next songs go in one every 250 ms (a burst of 39 stalled Soloist and the bridge); a new play drops the rest
    Timer { id: queueTimer; interval: 1500; repeat: true; property var rest: []
        onTriggered: { if (rest.length === 0) { stop(); return } interval = 250; root.send({ command: "add_to_queue", uri: rest.shift() }) } }
    // playback may sit on another device (the Spotify app): Orbit takes it over first, or "play" goes nowhere
    function wake(): void { if (!root.active) root.send({ command: "activate" }) }
    function resume(): void { root.wake(); root.send({ command: "play" }) }
    function pause(): void { root.send({ command: "pause" }) }
    // ---- Previous / Next use Orbit's own history. Orbit plays the song you click and queues the rest behind it, and to
    // Soloist queued songs have no "previous" but that first song: Previous kept going back to the same one.
    property var hist: []              // songs that really played, oldest first (the last one is playing now)
    property var fwd: []               // songs you went back from, so Next returns to them
    function nowMs(): real { return root.posMs + (root.speed > 0 ? (Date.now() - root.posAt) * root.speed : 0) }
    function jump(uri: string): void { root.wake(); root.ask(uri); root.send({ command: "activate" }); root.send({ command: "play", uri: uri }) }   // the queue stays
    property var expect: ({})          // songs Orbit just asked for: anything else arriving after a song ends is Spotify's own pick
    property double skipSentAt: 0
    property double changedAt: 0
    property bool nearEnd: false
    // the end of the list (autoplay off): like Spotify, the last song of it shows, stopped at its start
    property string stopOn: ""
    function endOfList(last: string): void {
        MusicStore.tell("End of the list")
        const u = last || root.listAll[root.listAll.length - 1] || ""
        if (!u) { root.pause(); return }
        root.stopOn = u; root.wantUri = u; root.jump(u)
    }
    property var queuedEver: ({})
    property string ctxUri: ""
    property double ctxAt: 0
    function okBack(u: string): bool { return root.listAll.indexOf(u) >= 0 || root.suggested[u] === true || root.queuedEver[u] === true }
    function ask(uri: string): void { if (!uri) return; const e = root.expect; e[uri] = Date.now(); root.expect = e }
    property double lastSkipAt: 0      // skipping through songs: Previous then always goes back, never "start again"
    function next(): void {
        root.wake(); root.lastSkipAt = Date.now()
        if (root.fwd.length > 0) { root.unfeed(); const f = root.fwd.slice(); const u = f.pop(); root.fwd = f; console.log("[skip] next: back to a song you left"); root.jump(u); return }
        // the next song is already in Soloist: skip to it, and count it used at once (Next pressed again before Soloist
        // answers must not skip again, into an empty queue, where Spotify plays songs of its own)
        if (root.fedUri !== "") { const f = root.fedUri; root.fedUri = ""; root.skipSentAt = Date.now(); root.ask(f); root.wantUri = f; root.send({ command: "skip_next" }); return }          // the next song is already in Soloist
        if (root.ownFeed || root.userQ.length > 0) { root.letPick = false; const n = root.takeNext(); if (n) { root.jump(n); return } }
        root.skipSentAt = Date.now(); root.send({ command: "skip_next" })
    }
    // Previous: Soloist's history also holds the leftovers skipped through above, so Previous could land on a song you
    // never heard. Those are stepped over (a few at most).
    property bool backing: false
    property int backTries: 0
    function previous(): void {
        root.wake()
        const skipping = Date.now() - root.lastSkipAt < 3000
        root.lastSkipAt = Date.now()
        // like Spotify: past the first 3 seconds, Previous starts the song again (not while you're skipping through)
        if (!skipping && root.nowMs() > 3000) { root.seek(0); root.uiSeekAt = 0; return }
        // (songs Spotify slipped in that Orbit skipped aren't gone back to)
        while (root.ownFeed && root.hist.length >= 2 && !root.okBack(root.hist[root.hist.length - 2])) { const hh = root.hist.slice(); hh.splice(hh.length - 2, 1); root.hist = hh }
        if (root.hist.length >= 2) {
            const h = root.hist.slice(); const cur = h.pop(); root.hist = h
            root.fwd = root.fwd.concat([cur])
            root.unfeed()
            console.log("[skip] previous: " + h.length + " songs of history")
            root.jump(h[h.length - 1])
            return
        }
        root.seek(0); root.uiSeekAt = 0  // nothing earlier: start this one again
    }
    // the clock moves to the new place at once, so the lyrics and the bar follow the click instead of bouncing back to the
    // old position until Soloist answers
    property double lastSeek: 0
    property real seekTarget: 0
    property double uiSeekAt: 0        // a seek you made (lyric click, dragging the bar), not Previous restarting the song
    function seek(ms: real): void {
        root.lastSeek = Date.now(); root.uiSeekAt = root.lastSeek; root.seekTarget = Math.round(ms)
        root.posMs = Math.round(ms); root.posAt = Date.now()
        root.rebuild()
        root.send({ command: "seek", position_ms: Math.round(ms) })
    }
    function setVolume(p: int): void { root.volume = p; root.send({ command: "set_volume", volume: p }) }
    function setShuffle(on: bool): void {
        if (root.ownFeed) {                  // Orbit's own list: shuffled (or put back in order) here, Soloist only holds the next song
            if (root.fedUri && root.fedFrom === "list") root.unfeed()          // the next song is chosen again
            root.shuffle = on; root.rebuild()
            const cur = root.item?.uri ?? ""
            // on: everything not played yet, mixed. Off: back to the list's order, carrying on after the song playing
            if (on) root.pending = root.shuffled(root.pending)
            else { const k = root.listAll.indexOf(cur); root.pending = k >= 0 ? root.listAll.slice(k + 1) : root.pending }
            return
        }
        root.send({ command: "set_shuffle", enabled: on })
    }
    function setRepeat(mode: string): void {
        if (root.ownFeed) {        // repeat the list is Orbit's (it refills the list); repeat one song is Soloist's
            root.repeat = mode; root.rebuild()
            root.send({ command: "set_repeat_track", enabled: mode === "track" }); root.send({ command: "set_repeat_context", enabled: false })
            return
        }
        // one song on its own is no list: told to repeat that, Soloist plays the same song for ever
        if (mode === "context" && (root.contextEntity?.uri ?? "spotify:track:").startsWith("spotify:track:")) { root.send({ command: "set_repeat_track", enabled: false }); root.send({ command: "set_repeat_context", enabled: false }); return }
        root.send({ command: "set_repeat_track", enabled: mode === "track" })
        root.send({ command: "set_repeat_context", enabled: mode === "context" })
    }
}
