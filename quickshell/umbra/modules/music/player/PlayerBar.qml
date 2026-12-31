import QtQuick
import qs.modules.music

// The player along the bottom: the song, the controls with the place in it, then volume and the panels.
Rectangle {
    id: root
    height: 96
    color: OrbitStyle.side
    readonly property var p: Playback.player
    readonly property bool narrow: MusicStore.narrow
    property real pos: 0
    Connections { target: MusicStore; function onTrackKeyChanged() { root.pos = 0 } }
    Timer { interval: 200; repeat: true; running: root.visible && MusicStore.active; triggeredOnStart: true; onTriggered: if (root.p) { root.p.positionChanged(); root.pos = root.p.position } }
    function clock(s: real): string { const n = Math.max(0, Math.round(s)); return Math.floor(n / 60) + ":" + (n % 60 < 10 ? "0" : "") + (n % 60) }

    // ---- the song. A click on the cover opens the full-screen lyrics
    Item {
        id: song
        x: 12; width: controls.x - x - 16; height: parent.height
        Cover { id: art; anchors.verticalCenter: parent.verticalCenter; size: 72; url: root.p?.trackArtUrl ?? ""
            Hit { anchors.fill: parent; tip: "Full screen"; onTapped: MusicStore.immersive = true } }
        TapHandler { acceptedButtons: Qt.RightButton; onTapped: e => { const it = MusicStore.player?.item; if (it?.uri) { const p = song.mapToItem(null, e.position.x, e.position.y); MusicStore.songMenu(it, p.x, p.y, null) } } }
        Column {
            id: names
            x: 88; anchors.verticalCenter: parent.verticalCenter; width: Math.min(parent.width - x - 48, Math.max(title.implicitWidth, by.implicitWidth + 4))
            Label { id: title; width: parent.width; height: 26; text: root.p?.trackTitle || "Nothing playing"; font.underline: alb.hovered
                Hit { id: alb; anchors.fill: parent; enabled: !!MusicStore.player?.item?.album?.id; onTapped: MusicStore.go("album", MusicStore.player.item.album) } }
            ArtistLinks { width: parent.width; height: 22; size: 14; artists: MusicStore.player?.item?.artists ?? []; fallback: root.p?.trackArtist ?? "" }
            Label { id: by; visible: false; size: 14; text: MusicStore.artistsOf(MusicStore.player?.item) || (root.p?.trackArtist ?? "") }
        }
        IconButton { visible: MusicStore.itemId !== ""; x: names.x + names.width + 8; anchors.verticalCenter: parent.verticalCenter
            icon: MusicStore.liked ? "check_circle" : "add_circle"; on: MusicStore.liked; tip: MusicStore.liked ? "Add to a playlist" : "Save to Liked Songs"; onTapped: MusicStore.plus() }
        OrbitIcon { visible: MusicStore.suggestedNow; x: names.x + names.width + 54; anchors.verticalCenter: parent.verticalCenter; name: "auto_awesome"; size: 16; color: OrbitStyle.accent
            HoverHandler { id: sg; onHoveredChanged: hovered ? MusicStore.showTip(sg, "Suggested by Spotify") : MusicStore.hideTip(sg) } }
    }

    // ---- the controls, and the place in the song under them, in the middle of the window
    Item {
        id: controls
        width: Math.round(root.narrow ? Math.min(400, root.width * 0.42) : Math.min(720, root.width * 0.40)); height: parent.height
        x: root.narrow ? root.width - width - ends.width - 36 : Math.round((root.width - width) / 2)       // half a screen: to the right, so the name keeps its room
        Transport { id: buttons; anchors.horizontalCenter: parent.horizontalCenter; y: 8; height: 48; spacing: 8 }
        Item {
            y: 60; width: parent.width; height: 24
            Label { width: 44; height: parent.height; size: 14; horizontalAlignment: Text.AlignRight; text: root.clock(root.pos); color: OrbitStyle.sub }
            SeekLine {
                x: 56; width: parent.width - 112; anchors.verticalCenter: parent.verticalCenter
                progress: (root.p?.length ?? 0) > 0 ? root.pos / root.p.length : 0
                say: f => root.clock((root.p?.length ?? 0) * f)
                onSeek: f => { if ((root.p?.length ?? 0) > 0) { root.p.position = root.p.length * f; root.pos = root.p.position } }
            }
            Label { anchors.right: parent.right; width: 44; height: parent.height; size: 14; text: root.clock(root.p?.length ?? 0); color: OrbitStyle.sub }
        }
    }

    // ---- volume, the panels, more
    Row {
        id: ends
        anchors { right: parent.right; rightMargin: 20; verticalCenter: parent.verticalCenter }
        IconButton { visible: !root.narrow; icon: MusicStore.volume === 0 ? "volume_off" : MusicStore.volume < 50 ? "volume_down" : "volume_up"; tip: MusicStore.volume === 0 ? "Unmute" : "Mute"; onTapped: MusicStore.toggleMute() }
        SeekLine { visible: !root.narrow; width: 120; say: f => Math.round(f * 100) + "%"; anchors.verticalCenter: parent.verticalCenter; live: true; progress: MusicStore.volume / 100
            onSeek: f => MusicStore.setVolume(Math.round(f * 100)); onWheeled: n => MusicStore.setVolume(Math.max(0, Math.min(100, MusicStore.volume + 5 * n))) }
        Item { visible: !root.narrow; width: 12; height: 1 }
        IconButton { icon: "queue_music"; on: MusicStore.panel === "queue"; tip: "Queue"; onTapped: MusicStore.togglePanel("queue") }
        IconButton { icon: "mic"; on: MusicStore.panel === "lyrics"; tip: "Lyrics in full screen"; onTapped: MusicStore.immersive = true }
        IconButton { visible: !root.narrow; icon: "picture_in_picture_alt"; on: MusicStore.miniOpen; tip: "Mini player"; onTapped: MusicStore.miniOpen = !MusicStore.miniOpen }
        IconButton { id: dots; icon: "more_horiz"; on: MusicStore.sleepOn || MusicStore.mix; tip: MusicStore.sleepOn ? "Sleep timer, " + MusicStore.sleepLeft : "More"
            onTapped: { const p = dots.mapToItem(null, dots.width, -8); MusicStore.menu = { type: "more", x: p.x, y: p.y, up: true } } }
    }
}
