import QtQuick
import qs.services
import qs.modules.bars

// The music along the bottom of the wallpaper, behind every window.
ShaderEffect {
    id: root
    visible: NowPlaying.isPlaying || ear.loud > 0
    readonly property SoundLevels ear: SoundLevels { live: NowPlaying.isPlaying; parts: 8 }
    readonly property vector2d itemSize: Qt.vector2d(width, height)
    readonly property color tone: BarStyle.accent
    readonly property vector4d l0: ear.a
    readonly property vector4d l1: ear.b
    readonly property vector4d l2: ear.c
    readonly property vector4d l3: ear.d
    fragmentShader: Qt.resolvedUrl("shaders/hill.frag.qsb")
}
