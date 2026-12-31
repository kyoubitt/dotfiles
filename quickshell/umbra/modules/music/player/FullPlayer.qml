import QtQuick
import qs.modules.bars
import qs.modules.music

// Full screen: the cover and controls on the left, the words on the right in white, the cover again behind it all.
Item {
    id: root
    anchors.fill: parent
    signal closeWindow()
    readonly property var p: Playback.player
    property real pos: 0
    FrameAnimation { running: root.visible && root.p !== null && Playback.isPlaying; onTriggered: root.pos = Playback.now() }
    Connections { target: MusicStore; function onTrackKeyChanged() { root.pos = 0 } }
    Component.onCompleted: root.pos = Playback.now()
    function clock(s: real): string { const n = Math.max(0, Math.round(s)); return Math.floor(n / 60) + ":" + (n % 60 < 10 ? "0" : "") + (n % 60) }
    function leave(): void { MusicStore.immersive = false }

    CoverTint { id: tint; url: root.p?.trackArtUrl ?? "" }
    // (without a cover: the wallpaper as frosted glass)
    Frost { anchors.fill: parent; visible: !ground.ready || tint.file === ""; cover: tint.average; drifts: Playback.isPlaying }
    CoverGround { id: ground; anchors.fill: parent; visible: tint.file !== ""; file: tint.file; drifts: Playback.isPlaying }
    // what the cover moves with: the low notes, only while this is on show and playing
    readonly property bool lively: visible && Playback.isPlaying && OrbitStyle.slow > 0
    SoundLevels { id: sound; live: root.lively; onPointsChanged: if (live && points.length > 0) Playback.level(points.reduce((a, b) => Math.max(a, b), 0)) }
    readonly property real beat: Math.min(1, (sound.notes[0] + sound.notes[1] + sound.notes[2]) / 2.4)
    // the buttons at the top go away while you only listen; any movement or key brings them back
    property bool idle: false
    function awake(): void { root.idle = false; quiet.restart() }
    Timer { id: quiet; interval: 4000; running: root.visible && Playback.isPlaying; onTriggered: root.idle = true }
    onVisibleChanged: root.awake()
    Connections { target: Playback; function onIsPlayingChanged() { root.awake() } }
    HoverHandler { cursorShape: root.idle ? Qt.BlankCursor : Qt.ArrowCursor; 
        property point last: Qt.point(-1, -1)          // (it also reports when only the page under the pointer moved)
        onPointChanged: { const p = point.scenePosition; if (Math.abs(p.x - last.x) + Math.abs(p.y - last.y) > 2) { last = Qt.point(p.x, p.y); root.awake() } } }
    // takes every click that is not on something here, so nothing behind it can be hit
    MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; hoverEnabled: true; preventStealing: true; onWheel: w => w.accepted = true }

    readonly property bool tight: width < 1150
    readonly property real art: Math.max(160, Math.min(600, height - 376, tight ? width * 0.36 : width * 0.33))
    Column {
        id: info
        x: root.tight ? 40 : 120; width: root.art; y: Math.max(56, Math.round((parent.height - height) / 2))
        // a little smaller while paused; while it plays it swells with the low notes, by one part in fifty at most
        Item { width: root.art; height: root.art
            Cover { size: root.art; url: root.p?.trackArtUrl ?? ""; scale: base + 0.02 * root.beat
                property real base: Playback.isPlaying ? 1 : 0.95
                Behavior on base { NumberAnimation { duration: OrbitStyle.slow * 1.5; easing.type: Easing.OutCubic } } } }
        Item { width: 1; height: 28 }
        Item {
            width: parent.width; height: 64
            Label { width: Math.min(implicitWidth, parent.width - 48); height: 36; size: root.tight ? 20 : 28; text: root.p?.trackTitle || "Nothing playing"; font.underline: alb.hovered
                Hit { id: alb; anchors.fill: parent; enabled: !!MusicStore.player?.item?.album?.id; onTapped: { root.leave(); MusicStore.go("album", MusicStore.player.item.album) } } }
            ArtistLinks { y: 36; width: parent.width - 48; height: 24; size: 18; artists: MusicStore.player?.item?.artists ?? []; fallback: root.p?.trackArtist ?? ""; onOpened: root.leave() }
            IconButton { visible: MusicStore.itemId !== ""; anchors { right: parent.right; verticalCenter: parent.verticalCenter } icon: MusicStore.liked ? "check_circle" : "add_circle"; size: 22; on: MusicStore.liked; tip: MusicStore.liked ? "Add to a playlist" : "Save to Liked Songs"; onTapped: MusicStore.plus() }
        }
        Item {
            width: parent.width; height: 40
            Label { height: 40; size: 14; text: root.clock(root.pos); color: OrbitStyle.sub; elide: Text.ElideNone }
            SeekLine { x: 48; width: parent.width - 96; anchors.verticalCenter: parent.verticalCenter; progress: (root.p?.length ?? 0) > 0 ? root.pos / root.p.length : 0
                onSeek: f => { if ((root.p?.length ?? 0) > 0) { root.p.position = root.p.length * f; root.pos = root.p.position } } }
            Label { anchors.right: parent.right; height: 40; size: 14; text: root.clock(root.p?.length ?? 0); color: OrbitStyle.sub; elide: Text.ElideNone }
        }
        Transport { big: true; anchors.horizontalCenter: parent.horizontalCenter; height: 76 }
    }
    LyricsView { x: info.x + info.width + (root.tight ? 32 : 104); y: 0; width: parent.width - x - (root.tight ? 60 : 64); height: parent.height; position: Math.max(0, root.pos - Playback.latency); idle: root.idle
        size: Math.round(MusicStore.lyricsBig * (root.tight ? 0.72 : 1)) }

    Item { anchors.fill: parent; opacity: root.idle ? 0 : 1; Behavior on opacity { NumberAnimation { duration: OrbitStyle.slow * 1.5 } }
    IconButton { x: 20; y: 10; icon: "keyboard_arrow_down"; size: 22; tip: "Back to Orbit"; onTapped: root.leave() }
    WindowButtons { anchors { right: parent.right; top: parent.top; rightMargin: 12; topMargin: 8 } sizes: false; onCloseWindow: root.closeWindow() } }
}
