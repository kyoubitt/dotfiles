import QtQuick
import Quickshell.Widgets
import qs.modules.music.orbit
import qs.modules.music

// The full-window player: the song on the left (big sharp cover, controls, seek), its words on the right.
// Cheap on purpose: the soft cover background is blurred once per song, and the clock only runs while this is open
// and the song is playing.
Item {
    id: root
    anchors.fill: parent
    signal closed()
    readonly property var p: Playback.player
    readonly property real dpr: Screen.devicePixelRatio
    property real pos: 0                 // seconds into the song, as heard
    readonly property real leftW: Math.max(360, Math.min(440, width * 0.34))

    // one clock, read each frame, only while this page is open and the music plays
    FrameAnimation {
        running: root.visible && root.p !== null && Playback.isPlaying
        onTriggered: root.pos = Playback.now()
    }
    Connections { target: MusicStore; function onTrackKeyChanged() { root.pos = 0 } }
    Component.onCompleted: root.pos = Playback.now()
    function fmt(t: real): string { const n = Math.max(0, Math.round(t)); return Math.floor(n / 60) + ":" + (n % 60 < 10 ? "0" : "") + (n % 60) }

    // solid under the soft cover, so the page behind never shows through
    Rectangle { anchors.fill: parent; color: "#0c0c10" }
    Backdrop2 { anchors.fill: parent }
    // Swallow every click, hover and scroll that is not on something here. The pages stay alive underneath this player,
    // and their TapHandlers still saw clicks through it: clicking a lyric line also "clicked" the song row hidden behind
    // it, which played that song (it looked like the lyric click skipped the song).
    MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; hoverEnabled: true; preventStealing: true; onWheel: wheel => wheel.accepted = true
        onPressed: mouse => { if (mouse.y < 64 && mouse.button === Qt.LeftButton) root.Window.window?.startSystemMove() }
        onDoubleClicked: mouse => { const w = root.Window.window; if (mouse.y < 64 && w) { if (w.visibility === Window.Maximized) w.showNormal(); else w.showMaximized() } } }

    // close
    Item {
        x: 24; y: 20; width: 40; height: 40
        Rectangle { anchors.fill: parent; radius: 20; color: ch.hovered ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(1, 1, 1, 0.07) }
        OrbitIcon { anchors.centerIn: parent; name: "keyboard_arrow_down"; size: 24; color: "#FFFFFF" }
        HoverHandler { id: ch }
        TapHandler { onTapped: root.closed() }
    }

    // round icon button used by the controls
    component Btn: Item {
        id: bt
        property string icon
        property bool on: false
        property bool green: false          // (kept for callers; "on" is always Spotify green now)
        property int size: 24
        signal tapped()
        width: 44; height: 44; anchors.verticalCenter: parent.verticalCenter
        Rectangle { anchors.fill: parent; radius: 22; color: bh.hovered ? Qt.rgba(1, 1, 1, 0.12) : "transparent"; Behavior on color { ColorAnimation { duration: 80 } } }
        OrbitIcon { anchors.centerIn: parent; name: bt.icon; fill: bt.on ? 1 : 0; size: bt.size; color: bt.on ? "#1ED760" : (bh.hovered ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.78)) }
        Rectangle { visible: bt.on && bt.icon !== "check_circle"; width: 4; height: 4; radius: 2; color: "#1ED760"; anchors.horizontalCenter: parent.horizontalCenter; y: parent.height - 5 }
        scale: btt.pressed ? 0.92 : 1
        Behavior on scale { NumberAnimation { duration: 70 } }
        HoverHandler { id: bh; cursorShape: Qt.PointingHandCursor }
        TapHandler { id: btt; onTapped: bt.tapped() }
    }

    // ---- the song
    Item {
        id: left
        x: 48; y: 0; width: root.leftW; height: parent.height
        readonly property real art: Math.max(160, Math.min(width, parent.height - 330))
        ClippingRectangle {
            id: cover
            x: Math.round((parent.width - width) / 8) * 4; y: Math.max(72, Math.round((parent.height - (left.art + 250)) / 8) * 4)
            width: left.art; height: left.art; radius: 24; color: Qt.rgba(1, 1, 1, 0.06)
            Image { anchors.fill: parent; source: CoverCache.src(root.p?.trackArtUrl ?? ""); sourceSize: Qt.size(Math.ceil(left.art * root.dpr), Math.ceil(left.art * root.dpr)); fillMode: Image.PreserveAspectCrop; asynchronous: true; smooth: true; mipmap: true; cache: true }
        }
        // "Playing from" over the cover, like Spotify's: a click opens the playlist / album
        Column {
            visible: MusicStore.fromName !== ""
            x: cover.x; y: cover.y - 52; width: cover.width; spacing: 2
            OText { width: parent.width; height: 16; horizontalAlignment: Text.AlignHCenter; text: MusicStore.fromKindLabel; font.pixelSize: 11; font.letterSpacing: 1.2; font.weight: Font.Bold; color: Qt.rgba(1, 1, 1, 0.55) }
            OText { anchors.horizontalCenter: parent.horizontalCenter; width: Math.min(implicitWidth, parent.width); height: 22; text: MusicStore.fromName; font.pixelSize: 15; font.weight: Font.Bold
                font.underline: fromHit.hovered; color: "#FFFFFF"
                Hit { id: fromHit; anchors.fill: parent; onTapped: MusicStore.openFrom() } }
        }
        Column {
            x: cover.x; y: cover.y + cover.height + 24; width: cover.width; spacing: 4
            Item {
                width: parent.width; height: 60
                // the title opens its album, each artist their page (the full player closes to show it)
                OText { x: 0; y: 0; width: Math.min(implicitWidth, parent.width - 100); height: 34; text: root.p?.trackTitle ?? "Nothing playing"; font.pixelSize: 26; font.weight: Font.DemiBold; font.underline: npAlbum.hovered
                    Hit { id: npAlbum; anchors.fill: parent; onTapped: { const a = MusicStore.player?.item?.album; if (a && a.id) { MusicStore.immersive = false; MusicStore.go("album", a) } } } }
                ArtistLinks { x: 0; y: 34; width: parent.width - 100; height: 24; pixelSize: 15; weight: Font.Medium; color: Qt.rgba(1, 1, 1, 0.62)
                    artists: MusicStore.player?.item?.artists ?? []; fallback: root.p?.trackArtist ?? ""; onOpened: MusicStore.immersive = false }
                Row {
                    anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; spacing: 0
                    Btn { icon: MusicStore.liked ? "check_circle" : "add_circle"; size: 24; on: MusicStore.liked; green: true; onTapped: MusicStore.plus() }
                    Btn { icon: "playlist_add"; size: 22; onTapped: MusicStore.addCurrentToPlaylist() }
                }
            }
            Item { width: 1; height: 8 }
            ThinSeek {
                width: parent.width; height: 20; tint: "#F2F2F2"; rest: Qt.rgba(1, 1, 1, 0.2)
                progress: (root.p && root.p.length > 0) ? Math.min(1, root.pos / root.p.length) : 0
                onSeek: f => { if (root.p && root.p.length > 0) { root.p.position = root.p.length * f; root.pos = root.p.position } }
            }
            Item { width: parent.width; height: 16
                OText { height: 16; text: root.fmt(root.pos); font.family: OrbitStyle.mono; font.pixelSize: 11; font.weight: Font.Normal; color: Qt.rgba(1, 1, 1, 0.5) }
                OText { anchors.right: parent.right; height: 16; width: 48; horizontalAlignment: Text.AlignRight; text: root.fmt(root.p?.length ?? 0); font.family: OrbitStyle.mono; font.pixelSize: 11; font.weight: Font.Normal; color: Qt.rgba(1, 1, 1, 0.5) } }
            Row {
                anchors.horizontalCenter: parent.horizontalCenter; height: 64; spacing: 8
                Btn { icon: MusicStore.smartShuffle ? "shuffle_smart" : "shuffle"; size: 22; on: MusicStore.shuffle; onTapped: MusicStore.toggleShuffle() }
                Btn { icon: "skip_previous"; size: 30; onTapped: MusicStore.skip(-1) }
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter; width: 56; height: 56; radius: 28; color: pp.pressed ? "#D4D4D4" : "#F2F2F2"
                    OrbitIcon { visible: !Playback.loading; anchors.centerIn: parent; name: Playback.isPlaying ? "pause" : "play_arrow"; fill: 1; size: 32; color: "#0E0E10" }
                    OrbitIcon { visible: Playback.loading; anchors.centerIn: parent; name: "progress_activity"; size: 28; color: "#0E0E10"
                        RotationAnimator on rotation { running: Playback.loading; from: 0; to: 360; duration: 900; loops: Animation.Infinite } }
                    TapHandler { id: pp; onTapped: Playback.toggle() }
                }
                Btn { icon: "skip_next"; size: 30; onTapped: MusicStore.skip(1) }
                Btn { icon: MusicStore.repeat === "track" ? "repeat_one" : "repeat"; size: 22; on: MusicStore.repeat !== "off"; onTapped: MusicStore.cycleRepeat() }
            }
        }
    }

    // ---- the words
    Lyrics2 {
        id: words
        x: left.x + left.width + 24; y: 64; width: parent.width - x - 32; height: parent.height - 88       // below the title strip
        position: Math.max(0, root.pos - Playback.latency)
        maxTime: (root.p?.length ?? 0) > 0 ? root.p.length - 20 : 1e9
        onSeekTo: t => { if (root.p && LyricsStore.key === LyricsStore.keyOf(root.p.trackTitle, root.p.trackArtist) && !(root.p.length > 0 && t > root.p.length - 20)) { root.p.position = Math.max(0, t); root.pos = Math.max(0, t) } }
    }
}
