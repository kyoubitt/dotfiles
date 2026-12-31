pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common
import qs.services

// What is playing, wherever it plays. With the Spotify app, that is the app's MPRIS player. With Orbit's own engine
// (librespot) there is no MPRIS, so the same shape is built from Spotify's player state, with the position carried
// forward locally between polls. Everything in the music window reads this, never MPRIS directly.
Singleton {
    id: root

    readonly property bool viaSoloist: EchoPlayer.engine === "soloist" && (Config.options?.music?.on ?? true)
    readonly property bool viaApi: (EchoPlayer.engine === "echo" && !MusicApi.limited) || root.viaSoloist
    readonly property var player: root.viaApi ? api : MprisController.activePlayer
    readonly property bool isPlaying: root.viaApi ? api.isPlaying : MprisController.isPlaying

    QtObject {
        id: api
        property string trackTitle: ""
        property string trackArtist: ""
        property string trackArtUrl: ""
        property real length: 0
        property bool isPlaying: false
        property bool feeding: false
        property real position: 0
        // so the bar and other places can use this like an MPRIS player
        readonly property string trackArtists: trackArtist
        function togglePlaying(): void { root.toggle() }
        function next(): void { root.next() }
        function previous(): void { root.previous() }
        property real fed: 0      // the last position we set ourselves: the window also emits positionChanged() just to refresh, which is not a seek
        onPositionChanged: if (!feeding && Math.abs(position - fed) > 0.8) { fed = position; root.hold(position); seekTimer.target = length > 4 ? Math.min(position, length - 3) : position; seekTimer.restart() }
    }
    // Spotify's own player (polled every few seconds): the clock runs from the last reading. It used to add 0.1 s per
    // 33 ms tick, three times too fast, so the lyrics ran ahead and snapped back at every poll.
    property real apiPos: 0
    property double apiAt: 0
    Connections { target: api
        function onIsPlayingChanged() { root.apiPos = api.position; root.apiAt = Date.now() }
        function onPositionChanged() { if (!api.feeding) { root.apiPos = api.position; root.apiAt = Date.now() } } }
    // a seek by the user: wait a beat so a drag is one request
    Timer { id: seekTimer; interval: 40; property real target: 0
        onTriggered: { if (root.viaSoloist) SoloistPlayer.seek(target * 1000); else { MusicApi.call("PUT", "/me/player/seek?position_ms=" + Math.round(target * 1000), null, null); root.later() } } }
    // between polls the position moves on its own
    Timer { interval: MusicStore.active ? 33 : 1000; repeat: true; running: root.viaApi && api.isPlaying     // 30 fps while the window is open: the seek bars glide
        onTriggered: {
            api.feeding = true
            // from Soloist's own clock reading, not by adding up ticks (a late tick would drift the lyrics)
            const h = root.held()
            api.position = h >= 0 ? h : root.viaSoloist ? Math.min(api.length, (SoloistPlayer.posMs + (SoloistPlayer.speed > 0 ? (Date.now() - SoloistPlayer.posAt) * SoloistPlayer.speed : 0)) / 1000)
                                           : Math.min(api.length, root.apiPos + (Date.now() - root.apiAt) / 1000)
            api.fed = api.position; api.feeding = false
        } }
    // A seek is believed for a moment: until Soloist catches up, the song clock follows the target, so the lyrics and
    // the bar never jump back to the old place.
    property real holdPos: 0
    property double holdAt: 0
    property double holdUntil: 0
    function hold(target: real): void { root.holdPos = target; root.holdAt = Date.now(); root.holdUntil = root.holdAt + 800 }
    function held(): real {
        if (Date.now() >= root.holdUntil) return -1
        return Math.min(api.length > 0 ? api.length : 1e9, root.holdPos + (api.isPlaying ? (Date.now() - root.holdAt) / 1000 : 0))
    }
    // The exact place in the song right now (seconds), read fresh from Soloist's clock: for things that move every frame.
    function now(): real {
        const h = root.held()
        if (h >= 0) return h
        if (root.viaSoloist && SoloistPlayer.posAt > 0)
            return Math.min(api.length, (SoloistPlayer.posMs + (SoloistPlayer.speed > 0 ? (Date.now() - SoloistPlayer.posAt) * SoloistPlayer.speed : 0)) / 1000)
        return root.player?.position ?? 0
    }

    // ---- audio delay: Soloist reports where it has decoded to, but you hear it later (the audio buffer and the converter).
    // Lyrics use now() minus this. It is measured on its own: when a song starts, the time from Soloist's "0:00" to
    // the moment cava first hears sound. The median of the last few songs is kept in a small state file.
    property real latency: 0.25            // seconds; replaced by the measurement once there is one
    property var latSamples: []
    property real armedAt: 0               // wall-clock ms at which the new song was at 0:00, 0 = not waiting
    property string armedUri: ""
    Connections {
        target: SoloistPlayer
        function onPosAtChanged() {
            const uri = SoloistPlayer.item?.uri ?? ""
            // a new song that just started playing from the top
            if (root.viaSoloist && uri !== "" && uri !== root.armedUri && SoloistPlayer.status === "playing" && SoloistPlayer.speed > 0 && SoloistPlayer.posMs < 1200) {
                root.armedUri = uri
                root.armedAt = SoloistPlayer.posAt - SoloistPlayer.posMs / SoloistPlayer.speed
                disarm.restart()
            }
        }
    }
    Timer { id: disarm; interval: 4000; onTriggered: root.armedAt = 0 }
    // told how loud it is by the full-screen player, which listens anyway. Only counts when it was silent first: from one
    // song into the next the old one is still heard.
    property bool wasQuiet: false
    function level(v: real): void {
        if (root.armedAt <= 0) { root.wasQuiet = false; return }
        if (v <= 1) root.wasQuiet = true
        else if (root.wasQuiet && v >= 6) { root.wasQuiet = false; root.heard(Date.now()) }
    }
    function heard(atMs: real): void {
        if (root.armedAt <= 0) return
        const lat = atMs - root.armedAt - 35              // ~one cava frame of its own delay
        root.armedAt = 0
        if (lat < 20 || lat > 700) { console.log("[latency] ignored " + Math.round(lat) + " ms"); return }
        const s = root.latSamples.concat([lat]).slice(-7)
        root.latSamples = s
        const sorted = s.slice().sort((a, b) => a - b)
        root.latency = sorted[Math.floor(sorted.length / 2)] / 1000
        console.log("[latency] measured " + Math.round(lat) + " ms, using " + Math.round(root.latency * 1000) + " ms (" + s.length + " songs)")
        latFile.setText(JSON.stringify({ samples: s }))
    }
    FileView { id: latFile; path: Quickshell.env("HOME") + "/.local/state/umbra-music/latency.json"
        onLoaded: { try { const s = JSON.parse(latFile.text()).samples ?? []; if (s.length > 0) { root.latSamples = s; const o = s.slice().sort((a, b) => a - b); root.latency = o[Math.floor(o.length / 2)] / 1000 } } catch (e) {} } }

    Timer { id: soon; interval: 450; onTriggered: MusicStore.refreshPlayer() }
    function later(): void { soon.restart() }

    // ---- instant feedback: a press shows its result at once, and the stale answers that Soloist still has in flight
    // for a moment cannot flip it back
    property real playHoldUntil: 0
    property bool playHold: false
    property bool loading: false
    property double loadingAt: 0
    function holdPlaying(v: bool): void { root.playHold = v; root.playHoldUntil = Date.now() + 700 }
    // something was clicked to play: show it now (name, picture, pause icon) while Soloist starts it
    function optimistic(name: string, sub: string, art: string): void {
        api.feeding = true
        if (name.length > 0) api.trackTitle = name
        api.trackArtist = sub
        if (art.length > 0) api.trackArtUrl = art
        api.position = 0; api.fed = 0
        api.feeding = false
        root.holdPlaying(true); api.isPlaying = true
        root.loading = true; root.loadingAt = Date.now(); loadingEnd.restart()
        console.log("[perf] play clicked")
    }
    Timer { id: loadingEnd; interval: 2500; onTriggered: root.loading = false }
    Connections { target: SoloistPlayer; function onStarted() { if (root.loading && Date.now() - root.loadingAt > 80) root.loading = false } }

    // called with every /me/player answer
    function feed(p: var): void {
        const it = p?.item
        if (!it) { api.feeding = true; api.isPlaying = false; api.feeding = false; return }     // nothing live: keep showing the last song
        api.feeding = true
        api.isPlaying = Date.now() < root.playHoldUntil ? root.playHold : (p?.is_playing ?? false)
        if (root.loading && (it?.name ?? "") !== api.trackTitle && Date.now() - root.loadingAt > 150) { root.loading = false; console.log("[perf] play -> new song shown after " + (Date.now() - root.loadingAt) + " ms") }
        else if (root.loading && (p?.is_playing ?? false) && Date.now() - root.loadingAt > 150) { root.loading = false; console.log("[perf] play -> playing after " + (Date.now() - root.loadingAt) + " ms") }
        api.trackTitle = it?.name ?? ""
        api.trackArtist = (it?.artists ?? []).map(a => a.name).join(", ")
        const imgs = it?.album?.images ?? []
        api.trackArtUrl = imgs.length > 0 ? imgs[0].url : ""
        api.length = (it?.duration_ms ?? 0) / 1000
        api.position = (p?.progress_ms ?? 0) / 1000; api.fed = api.position; root.apiPos = api.position; root.apiAt = Date.now()
        if (it.uri && it.uri !== root.lastUri) saveNew.restart()          // a new song at once, its place every few seconds
        root.lastUri = it.uri ?? root.lastUri
        saveLast.restart()
        api.feeding = false
    }

    function ping(): void {}
    // hand the player object to the bar and the lock screen, but only while Orbit is the engine
    readonly property var share: root.viaSoloist ? api : null
    onShareChanged: NowPlaying.orbit = root.share
    Component.onCompleted: NowPlaying.orbit = root.share

    // ---- the last song is remembered, so the window opens on it (paused) and play brings it back where it stopped
    property string lastUri: ""
    property real lastPos: 0
    FileView { id: lastFile; path: Quickshell.env("HOME") + "/.local/state/umbra-music/last.json"
        onLoaded: {
            try {
                const d = JSON.parse(lastFile.text())
                if (api.trackTitle === "" && d.title) {
                    api.feeding = true
                    api.trackTitle = d.title; api.trackArtist = d.artist ?? ""; api.trackArtUrl = d.art ?? ""; api.length = d.length ?? 0
                    api.position = d.position ?? 0; api.fed = api.position; api.isPlaying = false
                    api.feeding = false
                    root.lastUri = d.uri ?? ""; root.lastPos = d.position ?? 0
                }
            } catch (e) {}
        } }
    // while a song plays the place in it is saved every few seconds, so a restart can pick up where it was
    Timer { interval: 5000; repeat: true; running: root.viaApi && api.isPlaying; onTriggered: saveLast.restart() }
    Timer { id: saveNew; interval: 300; onTriggered: root.writeLast() }
    Timer { id: saveLast; interval: 3000; onTriggered: root.writeLast() }
    function writeLast(): void { if (api.trackTitle !== "") lastFile.setText(JSON.stringify({ uri: root.lastUri, title: api.trackTitle, artist: api.trackArtist, art: api.trackArtUrl, length: api.length, position: api.position })) }
    Timer { id: resumeAt; interval: 1800; property real ms: 0; onTriggered: if (ms > 3000) SoloistPlayer.seek(ms) }
    function toggle(): void {
        if (!root.viaApi) { MprisController.togglePlaying(); return }
        const was = api.isPlaying
        root.holdPlaying(!was); root.loadingAt = Date.now()
        console.log("[perf] " + (was ? "pause" : "resume") + " pressed")
        api.isPlaying = !was
        if (root.viaSoloist && SoloistPlayer.shape === null && root.lastUri !== "") {
            SoloistPlayer.ready(() => { const same = (SoloistPlayer.back?.uri ?? root.lastUri) === root.lastUri; SoloistPlayer.playAgain(root.lastUri); resumeAt.ms = same ? api.position * 1000 : 0; resumeAt.restart() }); return
        }
        if (root.viaSoloist) { if (was) SoloistPlayer.pause(); else SoloistPlayer.ready(() => SoloistPlayer.resume()); return }
        const go = () => { MusicApi.call("PUT", was ? "/me/player/pause" : "/me/player/play", null, null); root.later() }
        if (was) go(); else EchoPlayer.ready(go)
    }
    function next(): void { if (root.viaSoloist) SoloistPlayer.next(); else if (root.viaApi) { MusicApi.call("POST", "/me/player/next", null, null); root.later() } else MprisController.next() }
    function previous(): void { if (root.viaSoloist) SoloistPlayer.previous(); else if (root.viaApi) { MusicApi.call("POST", "/me/player/previous", null, null); root.later() } else MprisController.previous() }
}
