import QtQuick
import qs.modules.music

// Shuffle, previous, play, next, repeat.
Row {
    id: root
    property bool big: false
    spacing: big ? 4 : 0
    component B: IconButton { anchors.verticalCenter: parent.verticalCenter; width: root.big ? 48 : 40; height: width; size: root.big ? 24 : 22 }
    B { icon: MusicStore.smartShuffle ? "shuffle_smart" : "shuffle"; on: MusicStore.shuffle; tip: !MusicStore.shuffle ? "Shuffle" : MusicStore.smartShuffle ? "Turn smart shuffle off" : "Turn smart shuffle on"; onTapped: MusicStore.toggleShuffle() }
    B { icon: "skip_previous"; size: root.big ? 30 : 24; tip: "Previous"; onTapped: MusicStore.skip(-1) }
    Item {
        width: root.big ? 76 : 60; height: root.big ? 64 : 48; anchors.verticalCenter: parent.verticalCenter
        Rectangle {
            anchors.centerIn: parent; width: parent.height; height: width; radius: width / 2; color: hit.pressed ? OrbitStyle.sub : OrbitStyle.text
            readonly property color ink: OrbitStyle.light ? "#ffffff" : OrbitStyle.deep
            OrbitIcon { visible: !Playback.loading; anchors.centerIn: parent; name: Playback.isPlaying ? "pause" : "play_arrow"; fill: 1; size: root.big ? 32 : 26; color: parent.ink }
            OrbitIcon { visible: Playback.loading; anchors.centerIn: parent; name: "progress_activity"; size: root.big ? 30 : 24; color: parent.ink
                RotationAnimator on rotation { running: Playback.loading; from: 0; to: 360; duration: 900; loops: Animation.Infinite } }
        }
        Hit { id: hit; anchors.fill: parent; tip: Playback.isPlaying ? "Pause" : "Play"; onTapped: Playback.toggle() }
    }
    B { icon: "skip_next"; size: root.big ? 30 : 24; tip: "Next"; onTapped: MusicStore.skip(1) }
    B { icon: MusicStore.repeat === "track" ? "repeat_one" : "repeat"; on: MusicStore.repeat !== "off"; tip: MusicStore.repeat === "off" ? "Repeat" : MusicStore.repeat === "track" ? "Stop repeating" : "Repeat this song"; onTapped: MusicStore.cycleRepeat() }
}
