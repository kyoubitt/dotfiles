import QtQuick
import qs.modules.music

// The words in a small window: the line being sung, big, and the next two, dim. Lines wrap (two rows at most) instead
// of being cut with "…". One light timer, no animation, so it costs nothing. Click it to open the lyrics page.
Item {
    id: root
    readonly property var lines: LyricsStore.lines
    readonly property bool synced: LyricsStore.synced
    property real now: 0
    property int active: -1
    signal opened()

    Timer {
        interval: 120; repeat: true; running: root.visible && Playback.isPlaying
        onTriggered: {
            root.now = Playback.now() - Playback.latency
            if (!root.synced || root.lines.length === 0) { root.active = -1; return }
            let lo = 0, hi = root.lines.length - 1, at = -1
            while (lo <= hi) { const mid = (lo + hi) >> 1; if (root.lines[mid].t <= root.now + 0.1) { at = mid; lo = mid + 1 } else hi = mid - 1 }
            if (at !== root.active) root.active = at
        }
    }
    // a line may be empty (an instrumental gap): skip forward to the next one with words
    function lineAt(i: int): string {
        for (let k = i; k < root.lines.length && k < i + 3; k++) { const s = root.lines[k]?.s ?? ""; if (s.length > 0) return s }
        return ""
    }
    readonly property string cur: root.synced && root.active >= 0 ? lineAt(root.active) : ""
    readonly property string next1: root.synced ? lineAt(Math.max(0, root.active) + (root.cur.length > 0 ? 1 : 0)) : ""
    readonly property string next2: root.synced ? lineAt(Math.max(0, root.active) + (root.cur.length > 0 ? 2 : 1)) : ""

    Column {
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width; spacing: 10
        OText {
            width: parent.width; height: implicitHeight; wrapMode: Text.WordWrap; maximumLineCount: 2
            text: root.cur.length > 0 ? root.cur : (LyricsStore.state === "loading" ? "Finding the words…" : (root.lines.length > 0 && !root.synced ? "Lyrics are not timed for this song" : (LyricsStore.state === "none" ? "No lyrics for this song" : "♪")))
            font.pixelSize: 20; font.weight: Font.DemiBold; color: root.cur.length > 0 ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.5)
        }
        OText { visible: text.length > 0; width: parent.width; height: implicitHeight; wrapMode: Text.WordWrap; maximumLineCount: 2; text: root.next1; font.pixelSize: 15; color: Qt.rgba(1, 1, 1, 0.5) }
        OText { visible: text.length > 0; width: parent.width; height: implicitHeight; wrapMode: Text.WordWrap; maximumLineCount: 1; text: root.next2; font.pixelSize: 15; color: Qt.rgba(1, 1, 1, 0.3) }
    }
    TapHandler { onTapped: root.opened() }
}
