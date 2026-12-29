import QtQuick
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
    implicitHeight: 136

    ClippingRectangle {
        id: art
        x: 16; y: 16; width: 60; height: 60; radius: BarStyle.radiusMedium; color: BarStyle.cardHigh
        BarIcon { anchors.centerIn: parent; name: "music_note"; size: 26; color: BarStyle.subtext }
        Image { anchors.fill: parent; source: root.shown ? (root.player.trackArtUrl ?? "") : ""; fillMode: Image.PreserveAspectCrop; sourceSize: Qt.size(120, 120); asynchronous: true }
    }
    Column {
        x: 90; width: parent.width - x - 16; anchors.verticalCenter: art.verticalCenter; spacing: 2
        BarText { width: parent.width; elide: Text.ElideRight; text: root.player?.trackTitle ?? ""; font.weight: Font.DemiBold; font.pixelSize: BarStyle.px(15) }
        BarText { width: parent.width; elide: Text.ElideRight; text: root.player?.trackArtist ?? ""; visible: text !== ""; color: BarStyle.subtext }
    }
    // the sound itself, beside the buttons
    Row {
        x: 20; y: 92; height: 24; spacing: 4
        Repeater {
            model: 9
            Rectangle {
                required property int index
                readonly property real level: Math.max(0, Math.min(1, (root.points[Math.floor((index + 0.5) * root.points.length / 9)] ?? 0) / 1000))
                anchors.verticalCenter: parent.verticalCenter
                width: 3; height: 4 + (root.playing ? level * 20 : 0); radius: 1.5; color: BarStyle.accent
                Behavior on height { NumberAnimation { duration: 90; easing.type: Easing.OutQuad } }
            }
        }
    }
    Row {
        anchors { right: parent.right; rightMargin: 10 } y: 86; spacing: 2
        PanelButton { tone: "plain"; size: 36; radius: 18; icon: "skip_previous"; enabled: root.player?.canGoPrevious ?? false; opacity: enabled ? 1 : 0.4; onTapped: root.player.previous() }
        PanelButton { tone: "plain"; size: 36; radius: 18; icon: root.playing ? "pause" : "play_arrow"; enabled: root.player?.canTogglePlaying ?? false; opacity: enabled ? 1 : 0.4; onTapped: root.player.togglePlaying() }
        PanelButton { tone: "plain"; size: 36; radius: 18; icon: "skip_next"; enabled: root.player?.canGoNext ?? false; opacity: enabled ? 1 : 0.4; onTapped: root.player.next() }
    }
}
