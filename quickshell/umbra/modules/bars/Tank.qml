import QtQuick

// Liquid in a round glass: the battery panel's level, and what rises in a bubble while it is held.
ShaderEffect {
    property real level: 0
    property bool moving: false
    property color tone: BarStyle.accent
    property real radius: width / 2
    readonly property real fillLevel: Math.max(0, Math.min(1, level))
    property real swell: moving ? 1 : 0.45
    Behavior on swell { NumberAnimation { duration: BarStyle.ms(600) } }
    readonly property real waveAmp: fillLevel < 0.99 ? Math.min(width * 0.045 * swell, height * fillLevel, height * (1 - fillLevel)) : 0
    property vector2d itemSize: Qt.vector2d(width, height)
    property real phase: 0.6
    property real vertical: 1
    property color color1: Qt.darker(tone, 1.25)
    property color color2: tone
    property vector4d params: Qt.vector4d(1, 0, 0, 0)
    fragmentShader: Qt.resolvedUrl("../sessionScreen/fluid_wave.frag.qsb")
    NumberAnimation on phase { running: moving && visible && fillLevel > 0 && fillLevel < 1 && BarStyle.motion !== "off"; loops: Animation.Infinite; from: 0; to: Math.PI * 2; duration: 2600 }
}
