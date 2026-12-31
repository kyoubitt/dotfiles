import QtQuick

// Liquid in a rounded shape (shaders/tank.frag): the battery's level, and what fills a button while it is held.
ShaderEffect {
    property real level: 0
    property color tone: BarStyle.accent
    property real radius: width / 2
    property real wave: 0                   // how high the waves may go; none at the very bottom and top
    property int lap: 800                   // ms for one round of them
    property bool moving: level > 0 && level < 1
    readonly property real swell: level < 0.99 ? Math.max(0, Math.min(wave, height * level, height * (1 - level))) : 0
    property real beat: 0
    readonly property size size: Qt.size(width, height)
    fragmentShader: Qt.resolvedUrl("shaders/tank.frag.qsb")
    NumberAnimation on beat { running: moving && visible; loops: Animation.Infinite; from: 0; to: 2 * Math.PI; duration: lap }
}
