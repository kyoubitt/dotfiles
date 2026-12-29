import QtQuick
import QtQuick.Effects
import Quickshell.Widgets
import qs.services
import qs.modules.common
import qs.modules.bars

// The song in the lock panel: its picture, title and artist, and the buttons. It appears with the first song heard and
// stays when paused, so the music can be started again without unlocking.
LockTile {
    id: root
    property list<real> points: []
    readonly property var player: MprisController.activePlayer
    readonly property bool playing: player?.isPlaying ?? false
    property bool heard: false
    readonly property bool shown: (Config.options?.bars?.lock?.music ?? true) && heard && !!player && (player.trackTitle ?? "") !== ""
    onPlayingChanged: if (playing) heard = true
    Component.onCompleted: if (playing) heard = true
    visible: shown
    implicitHeight: 156
    property real far: 0
    Timer { running: root.shown && root.visible; interval: 1000; repeat: true; triggeredOnStart: true; onTriggered: { const p = root.player; if (typeof p?.positionChanged === "function") p.positionChanged(); root.far = (p?.length ?? 0) > 0 ? Math.max(0, Math.min(1, p.position / p.length)) : 0 } }

    // the cover, far out of focus, as the tile's own light
    ClippingRectangle {
        anchors.fill: parent; radius: root.radius; color: "transparent"
        Image {
            anchors.fill: parent; source: art.picture; sourceSize: Qt.size(24, 24); fillMode: Image.PreserveAspectCrop; smooth: true; asynchronous: true; opacity: 0.42
            layer.enabled: visible && status === Image.Ready
            layer.effect: MultiEffect { blurEnabled: true; blur: 1; blurMax: 48; autoPaddingEnabled: false }
        }
        // the sound along the bottom of it, and how far the song is
        SoundWave {
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; bottomMargin: 6 } height: 56
            live: root.playing && root.shown; feed: root.points; ceiling: 1000; gain: 1.35
            color: BarStyle.accent; other: WallustTheme.tones[1]; threads: 3; waves: 3.2; thick: 2.5; glow: 7; fades: true
        }
        Rectangle { anchors.bottom: parent.bottom; width: parent.width * root.far; height: 3; color: BarStyle.accent; visible: root.far > 0 }
    }
    ClippingRectangle {
        id: art
        readonly property string picture: root.shown ? String(root.player.trackArtUrl ?? "") : ""
        x: 16; y: 16; width: 60; height: 60; radius: BarStyle.radiusMedium; color: BarStyle.cardHigh
        BarIcon { anchors.centerIn: parent; name: "music_note"; size: 26; color: BarStyle.subtext }
        Image { anchors.fill: parent; source: art.picture; fillMode: Image.PreserveAspectCrop; sourceSize: Qt.size(120, 120); asynchronous: true }
    }
    Column {
        x: 90; width: parent.width - x - 16 - 116; anchors.verticalCenter: art.verticalCenter; spacing: 2
        BarText { width: parent.width; elide: Text.ElideRight; text: root.player?.trackTitle ?? ""; font.weight: Font.DemiBold; font.pixelSize: BarStyle.px(15) }
        BarText { width: parent.width; elide: Text.ElideRight; text: root.player?.trackArtist ?? ""; visible: text !== ""; color: BarStyle.subtext }
    }
    Row {
        anchors { right: parent.right; rightMargin: 10; verticalCenter: art.verticalCenter } spacing: 2
        PanelButton { tone: "plain"; size: 36; radius: 18; icon: "skip_previous"; enabled: root.player?.canGoPrevious ?? false; opacity: enabled ? 1 : 0.4; onTapped: root.player.previous() }
        PanelButton { tone: "plain"; size: 36; radius: 18; icon: root.playing ? "pause" : "play_arrow"; enabled: root.player?.canTogglePlaying ?? false; opacity: enabled ? 1 : 0.4; onTapped: root.player.togglePlaying() }
        PanelButton { tone: "plain"; size: 36; radius: 18; icon: "skip_next"; enabled: root.player?.canGoNext ?? false; opacity: enabled ? 1 : 0.4; onTapped: root.player.next() }
    }
}
