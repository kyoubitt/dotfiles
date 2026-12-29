import QtQuick

// The song as glowing threads: one small one in the bar, a wide one on the lock screen. A calm line when it is quiet.
ShaderEffect {
    id: root
    property bool live: visible
    property alias feed: ear.feed
    property alias ceiling: ear.ceiling
    property alias parts: ear.parts
    property color color: BarStyle.accent
    property color other: color
    property int threads: 1
    property real waves: 1.5
    property real thick: 2
    property real glow: 3
    property bool fades: false
    property real gain: 1

    readonly property SoundLevels ear: SoundLevels { id: ear; live: root.live }
    readonly property vector2d itemSize: Qt.vector2d(width, height)
    readonly property color toneA: color
    readonly property color toneB: other
    readonly property vector4d l0: ear.a.times(gain)
    readonly property vector4d l1: ear.b.times(gain)
    readonly property vector4d l2: ear.c.times(gain)
    readonly property vector4d l3: ear.d.times(gain)
    readonly property vector4d params: Qt.vector4d(ear.time, threads, waves, thick)
    readonly property vector4d more: Qt.vector4d(glow, fades ? 1 : 0, 0, 0)
    fragmentShader: Qt.resolvedUrl("shaders/sound.frag.qsb")
}
