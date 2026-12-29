import QtQuick
import qs.modules.bars

// The picture of the desktop giving way to the lock screen: a wave, broken glass, a page turning, fire, water, a flip or
// a bad signal. Whatever is under this item is what appears. Also the small previews in Settings.
Item {
    id: root
    property string kind: "wave"
    property Item picture                 // an Image or ShaderEffectSource of the desktop
    property bool running: play.running || rest.running
    property real reveal: 0
    signal finished()
    readonly property var lengths: ({ wave: 600, shatter: 1200, curl: 1050, burn: 1450, drop: 1350, flip: 1250, glitch: 1300 })
    readonly property int length: lengths[kind] ?? 600
    function start(): void { fx.seed = Math.random() * 100; play.restart() }
    // someone is typing already: what is left of it goes in a blink
    function hurry(): void { if (reveal < 1) { play.stop(); rest.restart() } }
    NumberAnimation { id: rest; target: root; property: "reveal"; to: 1; duration: 110; onFinished: root.finished() }
    NumberAnimation { id: play; target: root; property: "reveal"; from: 0; to: 1; duration: root.length; onFinished: root.finished() }

    ShaderEffect {
        id: fx
        anchors.fill: parent
        visible: root.reveal < 1
        readonly property color lit: Qt.tint(BarStyle.accent, Qt.rgba(1, 1, 1, 0.6))
        readonly property color dark: "#08080a"
        property var source: root.picture
        property vector2d itemSize: Qt.vector2d(width, height)
        property real reveal: root.reveal
        property real time: root.reveal * root.length / 1000
        property real seed: 1
        property real s28: 28 * height / 1080
        // the wave's five layers
        property color color0: dark
        property color color1: Qt.tint(dark, Qt.alpha(BarStyle.accent, 0.3))
        property color color2: Qt.tint(dark, Qt.alpha(BarStyle.accent, 0.6))
        property color color3: BarStyle.accent
        property color color4: lit
        property color rimColor: lit
        property color crackColor: BarStyle.accent
        property color accentColor: BarStyle.accent
        property color tintColor: BarStyle.accent
        property color shadowColor: dark
        property color crustColor: dark
        property color backColor: Qt.tint(dark, Qt.alpha(BarStyle.accent, 0.35))
        property color highlightColor: lit
        property color peachColor: BarStyle.accent
        property color redColor: Qt.darker(BarStyle.accent, 1.8)
        property color yellowColor: lit
        property color mauveColor: BarStyle.accent
        property color tealColor: Qt.hsla((BarStyle.accent.hslHue + 0.45) % 1, 0.6, 0.6, 1)
        property color textColor: "#ffffff"
        fragmentShader: Qt.resolvedUrl("shaders/" + root.kind + ".frag.qsb")
    }
}
