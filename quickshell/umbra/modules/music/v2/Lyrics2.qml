import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.music.orbit
import qs.modules.music

// The words. One clock (position, in seconds, as heard), one motion speed for everything, no effects on text: the line
// being sung is white and fills with light as it is sung, the rest are dim and fade with distance. A click lights the
// line at once and the list glides to it; a far jump snaps close first so nothing scrolls through dozens of rows.
Item {
    id: root
    property real position: 0
    property real size: 40
    property bool tools: false
    property real maxTime: 1e9               // the last second a click may seek to (song length minus a margin)
    signal seekTo(real seconds)

    readonly property int dur: 240                                  // the one animation time for everything here
    readonly property var lines: LyricsStore.lines
    readonly property bool synced: LyricsStore.synced

    // ---- per-song timing nudge (kept in the same small file as before)
    property real offset: 0
    property var offsets: ({})
    FileView { id: offFile; path: Quickshell.env("HOME") + "/.local/state/umbra-music/lyric-offsets.json"
        onLoaded: { try { root.offsets = JSON.parse(offFile.text()) } catch (e) {} ; root.offset = root.offsets[LyricsStore.key] ?? 0 } }
    Connections { target: LyricsStore; function onKeyChanged() { root.offset = root.offsets[LyricsStore.key] ?? 0; root.picked = -1; pickedEnd.stop() } }
    function nudge(d: real): void {
        root.offset = Math.round((root.offset + d) * 10) / 10
        const o = root.offsets
        if (Math.abs(root.offset) < 0.05) delete o[LyricsStore.key]; else o[LyricsStore.key] = root.offset
        root.offsets = o
        offFile.setText(JSON.stringify(o))
    }

    // ---- which line is being sung
    property int picked: -1                 // a line you just clicked: believed until the song's clock reaches it
    // (while paused the clock sits a hair before the line, the audio delay, so the clicked line stays lit until it plays)
    Timer { id: pickedEnd; interval: 1200; onTriggered: { if (Playback.isPlaying) root.picked = -1; else restart() } }
    onComputedChanged: if (root.picked >= 0 && root.computed === root.picked) { root.picked = -1; pickedEnd.stop() }
    readonly property int computed: {
        if (!synced || lines.length === 0) return -1
        let lo = 0, hi = lines.length - 1, at = -1
        const p = position + offset + 0.10
        while (lo <= hi) { const mid = (lo + hi) >> 1; if (lines[mid].t <= p) { at = mid; lo = mid + 1 } else hi = mid - 1 }
        return at
    }
    readonly property int active: picked >= 0 ? picked : computed
    onActiveChanged: follow()

    // ---- scrolling: one animation, centred on the active line. Scroll by hand and it stops following for a few seconds.
    property bool free: false
    Timer { id: freeTimer; interval: 5000; onTriggered: { root.free = false; root.follow() } }
    function backToLine(): void { root.free = false; freeTimer.stop(); root.follow() }
    function follow(): void {
        if (active < 0 || free) return
        const it = list.itemAtIndex(active)
        if (!it) { list.positionViewAtIndex(active, ListView.Center); return }
        const target = Math.max(-list.topMargin, Math.min(list.contentHeight - list.height + list.bottomMargin, it.y + it.height / 2 - list.height / 2))
        if (Math.abs(target - list.contentY) > list.height * 2) { list.contentY = target + (target > list.contentY ? -list.height : list.height) }
        glide.stop(); glide.to = target; glide.start()
    }
    // a soft ease-out glide: quick off the mark, settling gently onto the line
    NumberAnimation { id: glide; target: list; property: "contentY"; duration: 380; easing.type: Easing.OutCubic }

    ListView {
        id: list
        anchors.fill: parent
        anchors.topMargin: root.tools ? 48 : 0
        clip: true
        model: root.lines
        spacing: 6
        cacheBuffer: 800
        boundsBehavior: Flickable.StopAtBounds
        interactive: true
        onMovementStarted: { glide.stop(); root.free = true; freeTimer.restart() }
        topMargin: root.synced ? height / 2 : 24
        bottomMargin: root.synced ? height / 2 : 24
        onHeightChanged: root.follow()

        delegate: Item {
            id: ln
            required property var modelData
            required property int index
            width: ListView.view.width
            height: label.height + 24
            readonly property int dist: root.synced && root.active >= 0 ? Math.abs(index - root.active) : 0
            readonly property bool cur: root.synced ? index === root.active : false
            readonly property bool playable: !root.synced || (modelData.t - root.offset) <= root.maxTime
            // lines melt away at the top and bottom of the view (no layer or effect, so the text stays crisp)
            readonly property real vy: ln.y + ln.height / 2 - list.contentY
            readonly property real edge: Math.max(0, Math.min(1, Math.min(vy, list.height - vy) / 80))
            opacity: edge * (!root.synced ? 0.9 : (playable ? (cur ? 1 : (lnHov.hovered ? 0.75 : Math.max(0.10, 0.40 - (dist - 1) * 0.10))) : Math.min(0.18, Math.max(0.10, 0.40 - (dist - 1) * 0.10))))
            Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
            Rectangle { x: 4; anchors.verticalCenter: parent.verticalCenter; width: 4; radius: 2; color: MusicStore.accent
                height: ln.cur ? Math.min(parent.height - 24, 56) : 0; opacity: ln.cur ? 1 : 0
                Behavior on height { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                Behavior on opacity { NumberAnimation { duration: 200 } } }
            readonly property real nextT: index + 1 < root.lines.length ? root.lines[index + 1].t : modelData.t + 5

            OText {
                id: label
                x: 20; y: 12; width: ln.width - 40
                text: ln.modelData.s.length > 0 ? ln.modelData.s : "♪"
                wrapMode: Text.WordWrap; elide: Text.ElideNone
                horizontalAlignment: Text.AlignLeft
                font.pixelSize: root.size; font.weight: Font.Bold
                color: ln.cur ? Qt.rgba(1, 1, 1, 0.40) : "#FFFFFF"       // the sung line starts dim and fills to white
                height: implicitHeight
            }
            // the sung line fills with light, one wrapped row after the other; built only for that one line
            Loader {
                active: ln.cur
                anchors.fill: parent
                sourceComponent: Item {
                    Repeater {
                        model: Math.min(4, Math.max(1, label.lineCount))
                        delegate: Item {
                            id: row
                            required property int index
                            readonly property int n: Math.max(1, label.lineCount)
                            readonly property real rh: label.height / n
                            readonly property real f: Math.max(0, Math.min(1, (root.position + root.offset - ln.modelData.t) / Math.max(1.2, ln.nextT - ln.modelData.t)))
                            x: label.x; y: label.y + index * rh; height: rh
                            width: label.width * Math.max(0, Math.min(1, f * n - index))
                            clip: true
                            OText { y: -row.index * row.rh; width: label.width; height: label.height; text: label.text; wrapMode: Text.WordWrap; elide: Text.ElideNone
                                horizontalAlignment: Text.AlignLeft; font.pixelSize: label.font.pixelSize; font.weight: Font.Bold; color: "#FFFFFF" }
                        }
                    }
                }
            }
            HoverHandler { id: lnHov; cursorShape: root.synced ? Qt.PointingHandCursor : Qt.ArrowCursor }
            property real flash: 0
            SequentialAnimation { id: flashAnim
                NumberAnimation { target: ln; property: "flash"; to: 1; duration: 90; easing.type: Easing.OutQuad }
                NumberAnimation { target: ln; property: "flash"; to: 0; duration: 360; easing.type: Easing.OutCubic } }
            // press and click feedback: a soft white wash that blooms and fades, never moving the text
            Rectangle { anchors.fill: parent; anchors.margins: 2; radius: 12; color: "#FFFFFF"; opacity: ln.flash * 0.10 + (lnTap.pressed ? 0.05 : 0) + (lnHov.hovered && !ln.cur ? 0.04 : 0) }
            TapHandler {
                id: lnTap; enabled: root.synced
                onTapped: {
                    if (!ln.playable) { MusicStore.tell("That line is too close to the end of the song to jump to"); return }
                    // light the line now, glide to it, ask for the seek once; the song clock hold keeps it from bouncing back
                    root.free = false; freeTimer.stop()          // a click means "follow from here"
                    root.picked = ln.index; pickedEnd.restart(); flashAnim.restart()
                    root.seekTo(ln.modelData.t - root.offset)
                    root.follow()
                }
            }
        }
    }

    // ---- nothing to show
    Column {
        visible: root.lines.length === 0
        anchors.centerIn: parent; spacing: 8
        OText { anchors.horizontalCenter: parent.horizontalCenter; width: 420; horizontalAlignment: Text.AlignHCenter; font.pixelSize: 16; color: Qt.rgba(1, 1, 1, 0.6)
            text: LyricsStore.state === "loading" ? "Finding the words…" : (LyricsStore.state === "down" ? "The lyrics services are down, try again soon" : "No lyrics for this song") }
    }

    // ---- after you scroll away: one small pill back to the line being sung
    Rectangle {
        z: 3; anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 20 + (shown ? 0 : -8) }
        readonly property bool shown: root.free && root.synced && root.active >= 0
        Behavior on anchors.bottomMargin { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
        visible: opacity > 0.01; opacity: shown ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 120 } }
        width: backRow.implicitWidth + 32; height: 36; radius: 18
        color: backHit.hovered ? "#FFFFFF" : "#E8E8E8"
        scale: backHit.pressed ? 0.96 : 1
        Behavior on scale { NumberAnimation { duration: 80 } }
        Row { id: backRow; anchors.centerIn: parent; spacing: 6
            OrbitIcon { anchors.verticalCenter: parent.verticalCenter; name: "my_location"; size: 18; color: "#0E0E10" }
            OText { anchors.verticalCenter: parent.verticalCenter; text: "Now singing"; color: "#0E0E10"; font.pixelSize: 13; font.weight: Font.DemiBold; elide: Text.ElideNone } }
        Hit { id: backHit; anchors.fill: parent; onTapped: root.backToLine() }
    }
}
