import QtQuick
import qs.services
import qs.modules.common
import qs.modules.common.functions
import qs.modules.bars

// What is playing, as a card like the notifications under it. It appears with the first song heard and
// stays when paused, so the music can be started again without unlocking.
Item {
    id: root

    required property ShaderEffectSource backdrop
    property point origin
    property list<real> points: []
    readonly property var player: MprisController.activePlayer
    readonly property bool playing: player?.isPlaying ?? false
    property bool heard: false
    readonly property bool shown: heard && !!player && (player.trackTitle ?? "") !== ""
    onPlayingChanged: if (playing) heard = true
    Component.onCompleted: if (playing) heard = true

    implicitWidth: 420
    implicitHeight: 56
    property bool allowed: true
    visible: shown && allowed
    GlassPane { anchors.fill: parent; radius: 20; color: BarStyle.glassClear; backdrop: root.backdrop; frost: 4; origin: root.origin }

    // a click on the card is not a click on the lock screen
    MouseArea { anchors.fill: parent }

    Row {
        id: bars
        x: 16
        anchors.verticalCenter: parent.verticalCenter
        spacing: 3
        Repeater {
            model: 5
            Rectangle {
                required property int index
                readonly property real level: Math.max(0, Math.min(1, (root.points[Math.floor((index + 0.5) * root.points.length / 5)] ?? 0) / 1000))
                anchors.verticalCenter: parent.verticalCenter
                width: 3; height: 4 + (root.playing ? level * 22 : 0); radius: 1.5
                color: ScreenColors.accent
                Behavior on height { NumberAnimation { duration: 90; easing.type: Easing.OutQuad } }
            }
        }
    }
    Column {
        anchors.left: bars.right; anchors.leftMargin: 14
        anchors.right: buttons.left; anchors.rightMargin: 10
        anchors.verticalCenter: parent.verticalCenter
        spacing: 1
        LockText { width: parent.width; elide: Text.ElideRight; text: root.player?.trackArtist ?? ""; visible: text !== ""; font.pixelSize: 12; opacity: 0.65 }
        LockText { width: parent.width; elide: Text.ElideRight; text: root.player?.trackTitle ?? ""; font.pixelSize: 14 }
    }
    Row {
        id: buttons
        anchors.right: parent.right; anchors.rightMargin: 10
        anchors.verticalCenter: parent.verticalCenter
        spacing: 2
        Repeater {
            model: [
                { icon: "skip_previous", can: root.player?.canGoPrevious ?? false, run: () => root.player.previous() },
                { icon: root.playing ? "pause" : "play_arrow", can: root.player?.canTogglePlaying ?? false, run: () => root.player.togglePlaying() },
                { icon: "skip_next", can: root.player?.canGoNext ?? false, run: () => root.player.next() }
            ]
            delegate: Rectangle {
                id: button
                required property var modelData
                width: 34; height: 34; radius: 10
                color: ColorUtils.applyAlpha(ScreenColors.fg, area.pressed ? 0.2 : area.containsMouse ? 0.12 : 0)
                BarIcon { anchors.centerIn: parent; name: button.modelData.icon; size: 20; color: ScreenColors.fg; opacity: button.modelData.can ? 1 : 0.35 }
                MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; enabled: button.modelData.can; cursorShape: Qt.PointingHandCursor; onClicked: button.modelData.run() }
            }
        }
    }
}
