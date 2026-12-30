import QtQuick
import Quickshell.Widgets
import qs.services
import qs.modules.common
import qs.modules.bars

// The song on the lock screen: its picture, title and artist, and the buttons. It appears with the first song heard and
// stays when paused, so the music can be started again without unlocking.
Item {
    id: root
    property real k: 1
    property ShaderEffectSource backdrop
    readonly property var player: MprisController.activePlayer
    readonly property bool playing: player?.isPlaying ?? false
    property bool heard: false
    readonly property bool shown: (Config.options?.bars?.lock?.music ?? true) && heard && !!player && (player.trackTitle ?? "") !== ""
    onPlayingChanged: if (playing) heard = true
    Component.onCompleted: if (playing) heard = true
    visible: shown && opacity > 0; width: 420 * k; height: 76 * k
    LockGlass { anchors.fill: parent; k: root.k; backdrop: root.backdrop; origin: Qt.point(root.x, root.y) }

    MouseArea { anchors.fill: parent }        // a click beside the buttons is not one on the screen
    component Key: Item {
        id: key
        property string icon
        property bool can: false
        property bool main: false
        signal tapped()
        anchors.verticalCenter: parent.verticalCenter
        width: 44 * root.k; height: width; opacity: can ? 1 : 0.35
        Rectangle { anchors.fill: parent; radius: 10 * root.k; color: key.main ? (at.hovered ? Qt.lighter(ScreenColors.bright, 1.08) : ScreenColors.bright) : at.hovered && key.can ? Qt.alpha(ScreenColors.bright, 0.16) : "transparent" }
        BarIcon { anchors.centerIn: parent; name: key.icon; size: Math.round(26 * root.k); fill: 1; color: key.main ? ScreenColors.onAccent : ScreenColors.mid }
        HoverHandler { id: at; cursorShape: Qt.PointingHandCursor }
        TapHandler { enabled: key.can; onTapped: key.tapped() }
    }
    ClippingRectangle {
        id: art
        x: 10 * root.k; anchors.verticalCenter: parent.verticalCenter; width: 56 * root.k; height: width; radius: 10 * root.k; color: Qt.alpha(ScreenColors.bright, 0.14)
        BarIcon { anchors.centerIn: parent; name: "music_note"; size: Math.round(26 * root.k); fill: 1; color: ScreenColors.mid }
        Image { anchors.fill: parent; source: root.shown ? String(root.player.trackArtUrl ?? "") : ""; fillMode: Image.PreserveAspectCrop; sourceSize: Qt.size(128, 128); asynchronous: true }
    }
    Column {
        anchors.verticalCenter: parent.verticalCenter; x: 80 * root.k; width: keys.x - x - 10 * root.k; spacing: 2 * root.k
        LockText { width: parent.width; elide: Text.ElideRight; text: root.player?.trackTitle ?? ""; font.pixelSize: Math.round(18 * root.k); font.weight: Font.DemiBold }
        LockText { width: parent.width; elide: Text.ElideRight; visible: text !== ""; text: root.player?.trackArtist ?? ""; font.pixelSize: Math.round(15 * root.k); color: ScreenColors.soft }
    }
    Row {
        id: keys
        x: parent.width - width - 10 * root.k; anchors.verticalCenter: parent.verticalCenter; spacing: 2 * root.k
        Key { icon: "skip_previous"; can: root.player?.canGoPrevious ?? false; onTapped: root.player.previous() }
        Key { icon: root.playing ? "pause" : "play_arrow"; main: true; can: root.player?.canTogglePlaying ?? false; onTapped: root.player.togglePlaying() }
        Key { icon: "skip_next"; can: root.player?.canGoNext ?? false; onTapped: root.player.next() }
    }
}
