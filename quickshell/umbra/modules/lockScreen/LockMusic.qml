import QtQuick
import QtQuick.Effects
import Quickshell.Widgets
import qs.services
import qs.modules.common
import qs.modules.bars

// The song on the lock screen: its picture, title and artist, and the buttons. It appears with the first song heard and
// stays when paused, so the music can be started again without unlocking.
Item {
    id: root
    property list<real> points: []
    property Item stage: null                 // the panel it is in: the cover, far out of focus, is its light
    property real corners: 0
    readonly property var player: MprisController.activePlayer
    readonly property bool playing: player?.isPlaying ?? false
    property bool heard: false
    readonly property bool shown: (Config.options?.bars?.lock?.music ?? true) && heard && !!player && (player.trackTitle ?? "") !== ""
    onPlayingChanged: if (playing) heard = true
    Component.onCompleted: if (playing) heard = true
    visible: shown
    implicitHeight: 178
    readonly property bool tall: height > 250
    property real far: 0
    Timer { running: root.shown && root.visible; interval: 1000; repeat: true; triggeredOnStart: true; onTriggered: { const p = root.player; if (typeof p?.positionChanged === "function") p.positionChanged(); root.far = (p?.length ?? 0) > 0 ? Math.max(0, Math.min(1, p.position / p.length)) : 0 } }

    ClippingRectangle {
        parent: root.stage ?? root
        visible: root.shown; z: -1
        anchors.fill: parent; radius: root.corners; color: "transparent"
        Image {
            anchors.fill: parent; source: art.picture; sourceSize: Qt.size(24, 24); fillMode: Image.PreserveAspectCrop; smooth: true; asynchronous: true; opacity: 0.42
            layer.enabled: visible && status === Image.Ready
            layer.effect: MultiEffect { blurEnabled: true; blur: 1; blurMax: 48; autoPaddingEnabled: false }
        }
    }
    ClippingRectangle {
        id: art
        readonly property string picture: root.shown ? String(root.player.trackArtUrl ?? "") : ""
        width: root.tall ? 128 : 92; height: width; radius: BarStyle.radiusLarge; color: BarStyle.cardHigh
        x: root.tall ? Math.round((root.width - width) / 2) : 0
        BarIcon { anchors.centerIn: parent; name: "music_note"; size: 38; fill: 1; color: BarStyle.accent }
        Image { anchors.fill: parent; source: art.picture; fillMode: Image.PreserveAspectCrop; sourceSize: Qt.size(256, 256); asynchronous: true }
    }
    Column {
        x: root.tall ? 0 : art.width + 16; width: parent.width - x; spacing: 2
        y: root.tall ? art.height + 14 : Math.round((art.height - height) / 2)
        BarText { width: parent.width; elide: Text.ElideRight; horizontalAlignment: root.tall ? Text.AlignHCenter : Text.AlignLeft; text: root.player?.trackTitle ?? ""; font.weight: Font.Bold; font.pixelSize: BarStyle.px(20) }
        BarText { width: parent.width; elide: Text.ElideRight; horizontalAlignment: root.tall ? Text.AlignHCenter : Text.AlignLeft; text: root.player?.trackArtist ?? ""; visible: text !== ""; font.pixelSize: BarStyle.px(15); color: BarStyle.subtext }
    }
    Row {
        id: keys
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 16 } spacing: 14
        PanelButton { anchors.verticalCenter: parent.verticalCenter; tone: "plain"; size: 46; iconSize: 28; radius: 23; icon: "skip_previous"; enabled: root.player?.canGoPrevious ?? false; opacity: enabled ? 1 : 0.4; onTapped: root.player.previous() }
        PanelButton { tone: "filled"; size: 54; iconSize: 30; radius: 27; icon: root.playing ? "pause" : "play_arrow"; enabled: root.player?.canTogglePlaying ?? false; opacity: enabled ? 1 : 0.4; onTapped: root.player.togglePlaying() }
        PanelButton { anchors.verticalCenter: parent.verticalCenter; tone: "plain"; size: 46; iconSize: 28; radius: 23; icon: "skip_next"; enabled: root.player?.canGoNext ?? false; opacity: enabled ? 1 : 0.4; onTapped: root.player.next() }
    }
    SoundWave {
        visible: root.tall
        anchors { left: parent.left; right: parent.right; bottom: keys.top; bottomMargin: 6 } height: 60
        live: root.playing && root.shown; feed: root.points; ceiling: 1000; gain: 1.35
        color: BarStyle.accent; other: WallustTheme.tones[1]; threads: 3; waves: 3.2; thick: 2.5; glow: 7; fades: true
    }
    // how far the song is
    Rectangle { anchors { left: parent.left; right: parent.right; bottom: parent.bottom } height: 4; radius: 2; color: BarStyle.cardHigh
        Rectangle { width: parent.width * root.far; height: 4; radius: 2; color: BarStyle.accent } }
}
