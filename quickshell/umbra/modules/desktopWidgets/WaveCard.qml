import QtQuick
import qs.services
import qs.modules.bars

// The sound itself, as three threads of light.
CardFrame {
    id: root
    implicitWidth: 336; implicitHeight: 136
    SoundWave { anchors.fill: parent; visible: NowPlaying.isPlaying; live: visible && root.visible; threads: 3; thick: 3; glow: 6; other: BarStyle.text }
    BarText { anchors.centerIn: parent; visible: !NowPlaying.isPlaying; text: "Moves with your music"; color: BarStyle.subtext }
}
