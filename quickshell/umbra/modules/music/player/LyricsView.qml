import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.bars
import qs.modules.music

// The words. Each one lights up as it is sung (white in full screen, the wallpaper's accent colour beside the page) and keeps a
// softer shade of that afterwards; what is still to come is quieter but always readable. While nobody sings, five bars move with the music and fill up until the
// words are back. A click on a line jumps there. Scroll by hand and it stops following for a few seconds.
Item {
    id: root
    property real position: 0                   // seconds, as heard
    property real size: 20
    readonly property bool big: size >= 40
    property bool idle: false                   // nobody touches the mouse: no pointer over the words
    readonly property var lines: root.timed(LyricsStore.lines)
    readonly property bool sweeps: synced && !LyricsStore.estimated        // the lines have real times, so the words can too
    readonly property real now: position + offset          // never ahead of the voice
    readonly property color sungColor: big ? OrbitStyle.text : OrbitStyle.accent
    readonly property color pastColor: big ? Qt.alpha(OrbitStyle.text, 0.72) : OrbitStyle.mix(OrbitStyle.accent, OrbitStyle.deep, OrbitStyle.light ? 0.10 : 0.15)

    // ---- when each word is sung. Few songs say so: for the others it follows from the line's time, how long the words
    // are, and how fast this song goes. Where nobody sings for a while, a line without words is put in.
    function cut(s: string): var {
        const out = []
        for (const w of s.split(/\s+/)) {
            if (w === "") continue
            const parts = /[\u3040-\u30ff\u3400-\u9fff]/.test(w) ? w.match(/[\u3040-\u30ff\u3400-\u9fff]|[^\u3040-\u30ff\u3400-\u9fff]+/g) : [w]     // Chinese and Japanese have no spaces
            parts.forEach((x, i) => out.push({ s: x, gap: i === parts.length - 1 }))
        }
        return out
    }
    function timed(from: var): var {
        if (!LyricsStore.synced || from.length === 0) return from.map(l => ({ t: l.t, s: l.s, words: root.cut(l.s) }))
        const real = !LyricsStore.estimated, end = root.length > 0 ? root.length : from[from.length - 1].t + 8
        const L = from.map(l => ({ t: l.t, s: l.s, w: l.w, words: root.cut(l.s) }))
        const weight = l => l.words.reduce((a, x) => a + x.s.length + 2, 0)
        const till = i => i + 1 < L.length ? L[i + 1].t : Math.max(L[i].t + 1, end)
        const paces = L.map((l, i) => l.words.length > 0 ? (till(i) - l.t) / weight(l) : 0).filter(x => x > 0).sort((a, b) => a - b)
        const pace = (paces[Math.floor(paces.length * 0.5)] ?? 0.06) * 1.2
        const out = [], rest = (a, b) => { const p = out[out.length - 1]; if (p?.rest) p.end = b; else if (b - a > 3) out.push({ t: a, s: "", words: [], rest: true, end: b }) }
        if (real && L[0].t > 4 && L[0].words.length > 0) rest(0, L[0].t)
        L.forEach((l, i) => {
            const next = till(i)
            if (l.words.length === 0) { if (real) rest(l.t, next); return }
            const all = weight(l), span = Math.min((next - l.t) * 0.95, all * pace)
            const known = l.w && l.w.length === l.words.length
            let at = l.t + (known || !real ? 0 : 0.1)          // a guess: rather a little late than early
            l.words.forEach((x, k) => {
                x.t = known ? l.w[k].t : at
                x.d = known ? Math.max(0.08, l.w[k].d ?? Math.min(1.5, (l.w[k + 1]?.t ?? Math.min(next, x.t + 0.6)) - x.t)) : (x.s.length + 2) / all * span
                at = x.t + x.d
            })
            out.push({ t: l.t, s: l.s, words: l.words })
            if (real && next - at > 7 && i + 1 < L.length && L[i + 1].words.length > 0) rest(at + 0.6, next)
        })
        return out
    }
    readonly property bool synced: LyricsStore.synced
    readonly property real length: Playback.player?.length ?? 0
    readonly property real maxTime: length > 0 ? length - 20 : 1e9        // the last second a click may seek to
    function seekTo(t: real): void {
        const p = Playback.player
        if (p && LyricsStore.key === LyricsStore.keyOf(p.trackTitle, p.trackArtist) && t <= root.maxTime) p.position = Math.max(0, t)
    }

    // a song's own timing correction, when one was saved
    property var offsets: ({})
    readonly property real offset: root.offsets[LyricsStore.key] ?? 0
    // Ctrl and the wheel: this song's words earlier or later, kept for next time
    function nudge(by: real): void {
        if (!root.synced || LyricsStore.key === "") return
        const v = Math.round(((root.offsets[LyricsStore.key] ?? 0) + by) * 10) / 10, m = Object.assign({}, root.offsets)
        if (v === 0) delete m[LyricsStore.key]; else m[LyricsStore.key] = Math.max(-10, Math.min(10, v))
        root.offsets = m; offFile.setText(JSON.stringify(m))
        MusicStore.tell(v === 0 ? "Lyrics on time" : "Lyrics " + Math.abs(v).toFixed(1) + " s " + (v > 0 ? "earlier" : "later"))
    }
    FileView { id: offFile; path: Quickshell.env("HOME") + "/.local/state/umbra-music/lyric-offsets.json"; printErrors: false; onLoaded: { try { root.offsets = JSON.parse(offFile.text()) } catch (e) {} } }
    Connections { target: LyricsStore; function onKeyChanged() { root.picked = -1; pickedEnd.stop(); root.free = false } }

    // ---- which line is being sung
    property int picked: -1                     // a line you just clicked: believed until the song's clock reaches it
    // (while paused the clock sits a hair before the line, the audio delay, so the clicked line stays lit until it plays)
    Timer { id: pickedEnd; interval: 1200; onTriggered: { if (Playback.isPlaying) root.picked = -1; else restart() } }
    onComputedChanged: if (root.picked >= 0 && root.computed === root.picked) { root.picked = -1; pickedEnd.stop() }
    readonly property int computed: {
        if (!synced || lines.length === 0) return -1
        let lo = 0, hi = lines.length - 1, at = -1
        const p = root.now
        while (lo <= hi) { const mid = (lo + hi) >> 1; if (lines[mid].t <= p) { at = mid; lo = mid + 1 } else hi = mid - 1 }
        return at
    }
    readonly property int active: picked >= 0 ? picked : computed
    // the list sets off a moment before the next line begins, so the line is in its place when it is sung
    readonly property int heading: picked < 0 && computed >= 0 && computed + 1 < lines.length && lines[computed + 1].t <= now + 0.35 ? computed + 1 : active
    onHeadingChanged: follow()
    onLinesChanged: Qt.callLater(root.follow)          // (better times came in while the song plays: stay where it is)

    // ---- scrolling: the line being sung stays a little above the middle
    property bool free: false
    Timer { id: freeTimer; interval: 5000; onTriggered: { root.free = false; root.follow() } }
    function follow(): void {
        if (heading < 0 || free) return
        const it = list.itemAtIndex(heading)
        if (!it) { list.positionViewAtIndex(heading, ListView.Center); return }
        const target = Math.max(-list.topMargin, Math.min(list.contentHeight - list.height + list.bottomMargin, it.y + it.height / 2 - list.height * 0.4))
        if (Math.abs(target - list.contentY) > list.height * 2) list.contentY = target + (target > list.contentY ? -list.height : list.height)
        // the list is there at once and every line follows it on a soft spring, the ones further down a little slower
        const by = Math.round(target) - list.contentY
        if (Math.abs(by) < 1) return
        list.contentY += by
        root.moved(by)
    }
    signal moved(by: real)
    // what the bars move with; it only listens while they are on show
    readonly property bool resting: root.synced && root.active >= 0 && root.lines[root.active]?.rest === true
    SoundLevels { id: sound; parts: 5; live: root.visible && root.resting && Playback.isPlaying && OrbitStyle.slow > 0 }
    onSizeChanged: Qt.callLater(root.follow)

    ListView {
        id: list
        anchors.fill: parent
        clip: true
        model: root.lines
        cacheBuffer: 800
        boundsBehavior: Flickable.StopAtBounds
        onMovementStarted: { root.free = true; freeTimer.restart() }
        topMargin: root.synced ? height * 0.4 : 8
        bottomMargin: root.synced ? height * 0.6 : 24
        onHeightChanged: Qt.callLater(root.follow)
        onWidthChanged: Qt.callLater(root.follow)         // (lines wrap anew: every place below them moves)
        Component.onCompleted: Qt.callLater(root.follow)
        delegate: Item {
            id: ln
            required property var modelData
            required property int index
            readonly property bool cur: root.synced && index === root.active
            readonly property bool playable: root.synced && (modelData.t - root.offset) <= root.maxTime
            readonly property bool past: root.synced && index < root.active
            readonly property bool rest: modelData.rest === true
            readonly property bool rtl: /[\u0590-\u08ff]/.test(modelData.s)
            readonly property real space: Math.round(root.size * 0.25)
            // the lines close to the one being sung are a little clearer than the ones far away
            readonly property color quiet: !root.synced ? OrbitStyle.text : root.big ? Qt.alpha(OrbitStyle.text, cur ? 0.54 : 0.5) : cur || index === root.active + 1 ? OrbitStyle.sub : OrbitStyle.faint
            width: ListView.view.width
            height: (rest ? Math.round(root.size * 1.2) : Math.max(words.height, Math.round(root.size * 0.6))) + Math.round(root.size * (root.big ? 0.42 : 0.6))
            // lines fade out before the edge would cut them in half
            readonly property real inside: Math.min(y - list.contentY, list.contentY + list.height - y - height) / Math.max(1, root.size) + 0.3
            opacity: root.free || !root.synced ? 1 : Math.max(0, Math.min(1, inside))
            Behavior on opacity { NumberAnimation { duration: OrbitStyle.slow * 3 } }
            property real shift: 0
            transform: Translate { y: ln.shift }
            Connections { target: root; function onMoved(by) { if (OrbitStyle.slow > 0) { ln.shift += by; settle.start() } } }
            // a spring that never swings past its end; a new line on the way there only bends the movement, it does not restart it
            FrameAnimation { id: settle
                property real speed: 0
                onTriggered: {
                    const w = (9.5 - Math.max(0, Math.min(5, ln.index - root.heading)) * 0.7) / BarStyle.pace, dt = Math.min(0.05, frameTime), k = speed + w * ln.shift, e = Math.exp(-w * dt), x = ln.shift + k * dt
                    ln.shift = x * e; speed = (k - w * x) * e
                    if (Math.abs(ln.shift) < 0.2 && Math.abs(speed) < 4) { ln.shift = 0; speed = 0; stop() }
                } }
            Rectangle { x: root.big ? 0 : 8; width: parent.width - 2 * x; height: parent.height; radius: OrbitStyle.radius; color: tap.pressed ? OrbitStyle.press : hov.hovered && ln.playable && !ln.cur ? OrbitStyle.hover : "transparent" }
            Flow {
                id: words
                visible: !ln.rest
                x: root.big ? 16 : 20; width: parent.width - 2 * x + ln.space; anchors.verticalCenter: parent.verticalCenter
                layoutDirection: ln.rtl ? Qt.RightToLeft : Qt.LeftToRight
                Repeater {
                    model: ln.modelData.words
                    delegate: Item {
                        id: word
                        required property var modelData
                        // how much of it has been sung, 0 to 1
                        readonly property real sung: ln.past ? 1 : !ln.cur ? 0 : !root.sweeps ? 1 : root.now >= modelData.t + modelData.d ? 1 : root.now <= modelData.t ? 0 : (root.now - modelData.t) / modelData.d
                        width: under.width + (modelData.gap ? ln.space : 0); height: under.height
                        // in full screen a word steps up a little as it is sung, and stays there until the line is over
                        transform: Translate { y: root.big && ln.cur && word.sung > 0 && root.sweeps ? -Math.round(root.size * 0.05) : 0; Behavior on y { NumberAnimation { duration: OrbitStyle.slow * 3; easing.type: Easing.InOutSine } } }
                        Label { id: under; visible: word.sung < 1; width: Math.min(implicitWidth, words.width - ln.space); text: word.modelData.s; size: root.size; font.weight: 600; wrapMode: Text.WrapAnywhere; elide: Text.ElideNone
                            color: ln.quiet; Behavior on color { ColorAnimation { duration: OrbitStyle.slow } } }
                        Item {
                            visible: word.sung > 0; clip: word.sung < 1; height: parent.height
                            x: ln.rtl ? under.width - width : 0; width: under.width * word.sung
                            Label { x: -parent.x; width: under.width; text: word.modelData.s; size: root.size; font.weight: 600; wrapMode: Text.WrapAnywhere; elide: Text.ElideNone
                                color: ln.past ? root.pastColor : root.sungColor; Behavior on color { ColorAnimation { duration: OrbitStyle.slow * 3 } } }
                        }
                    }
                }
            }
            // nobody sings: the bars move with the music and fill from left to right until the words are back
            Row {
                id: bars
                visible: ln.rest; x: root.big ? 16 : 20; height: parent.height; spacing: Math.round(root.size * 0.16)
                readonly property real done: ln.past ? 1 : ln.cur ? Math.max(0, Math.min(1, (root.now - ln.modelData.t) / Math.max(0.1, (ln.modelData.end ?? 0) - ln.modelData.t))) : 0
                Repeater { model: 5
                    Rectangle { id: b; required property int index
                        readonly property real part: Math.max(0, Math.min(1, bars.done * 5 - index))
                        width: Math.max(3, Math.round(root.size * 0.13)); radius: 2; anchors.verticalCenter: parent.verticalCenter
                        height: Math.round(root.size * (0.24 + (ln.cur ? 0.86 * Math.min(1, sound.notes[index * 3 + 1] * 1.4) : 0)))
                        color: root.big ? Qt.alpha(OrbitStyle.text, ln.past ? 0.72 : 0.5 + 0.5 * part) : OrbitStyle.mix(OrbitStyle.mix(OrbitStyle.deep, OrbitStyle.text, 0.62), ln.past ? root.pastColor : root.sungColor, part) } }
            }
            HoverHandler { id: hov; cursorShape: root.idle ? Qt.BlankCursor : ln.playable ? Qt.PointingHandCursor : Qt.ArrowCursor }
            TapHandler {
                id: tap; enabled: root.synced
                onTapped: {
                    if (!ln.playable) { MusicStore.tell("That line is too close to the end of the song to jump to"); return }
                    root.free = false; freeTimer.stop()                     // a click means "follow from here"
                    root.picked = ln.index; pickedEnd.restart()
                    root.seekTo(ln.modelData.t - root.offset)
                    root.follow()
                }
            }
        }
    }
    Label { visible: root.lines.length === 0; x: root.big ? 16 : 20; y: root.big ? parent.height * 0.4 : 8; width: parent.width - 2 * x; height: implicitHeight; wrapMode: Text.Wrap; size: root.big ? 28 : 14; color: OrbitStyle.sub
        text: !(Playback.player?.trackTitle) ? "Play a song to see its words here" : LyricsStore.state === "loading" ? "Finding the words" : LyricsStore.state === "down" ? "The lyrics services are down, try again later" : "No lyrics for this song" }

    // only the wheel, before the list gets it
    MouseArea { anchors.fill: parent; acceptedButtons: Qt.NoButton
        onWheel: w => { w.accepted = (w.modifiers & Qt.ControlModifier) !== 0; if (w.accepted) root.nudge(w.angleDelta.y > 0 ? 0.1 : -0.1); else { root.free = true; freeTimer.restart() } } }

    // after you scroll away: back to the line being sung
    Popup {
        visible: root.free && root.synced && root.active >= 0
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 16 }
        width: back.width; height: back.height; radius: 7
        PushButton { id: back; text: "Back to the song"; icon: "my_location"; onTapped: { root.free = false; freeTimer.stop(); root.follow() } }
    }
}
