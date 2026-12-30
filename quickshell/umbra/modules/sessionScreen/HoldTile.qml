import QtQuick
import qs.modules.common
import qs.modules.bars
import qs.modules.lockScreen
import qs.modules.bars.ilya as Ilya

// A button of the power menu and of the lock screen's corner, the login screen's: hold it (mouse, finger or Enter) and liquid
// runs through it from the left; when it is full it acts. Letting go drains it. The heavier the action, the longer the hold.
// The liquid is from the Material You theme by Darkkal44 (MIT).
Item {
    id: root
    required property string icon
    required property string label
    property color tone: ScreenColors.mid
    property real weight: 1
    property bool selected: false
    property real k: 1
    property ShaderEffectSource backdrop
    property point origin                           // of this button, on the backdrop
    property bool told: false                       // after a tap: says what to do
    readonly property alias hovered: hold.hovered
    signal activated()
    signal tapped()
    function press(): void { hold.keyDown() }
    function release(): void { hold.keyUp() }
    function reset(): void { hold.reset() }
    height: 64 * k

    component Face: Row {
        property color ink
        anchors.verticalCenter: parent.verticalCenter; spacing: 12 * root.k
        x: Math.round((root.width - width) / 2)
        BarIcon { anchors.verticalCenter: parent.verticalCenter; name: root.icon; size: Math.round(24 * root.k); fill: 1; color: parent.ink }
        LockText { anchors.verticalCenter: parent.verticalCenter; text: root.told ? "Keep holding" : root.label; color: parent.ink; font.pixelSize: Math.round(20 * root.k); font.weight: Font.DemiBold }
    }
    Item {
        id: tile
        anchors.fill: parent
        scale: hold.holding && !hold.fired ? 0.98 : 1
        Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
        LockGlass { anchors.fill: parent; k: root.k; backdrop: root.backdrop; origin: root.origin; bright: hold.resting || hold.level > 0 }
        Face { ink: root.tone }
        ShaderEffect {
            anchors.fill: parent; visible: hold.level > 0.001
            property real radius: 16 * root.k
            property real fillLevel: hold.level
            property real waveAmp: hold.level < 0.99 ? Math.min(12 * root.k, width * hold.level, width * (1 - hold.level)) * Math.sin(hold.level * Math.PI) : 0
            property vector2d itemSize: Qt.vector2d(width, height)
            property real phase: 0
            property real vertical: 0
            property color color1: Qt.darker(root.tone, 1.12)
            property color color2: root.tone
            property vector4d params: Qt.vector4d(1, 0, 0, 0)
            fragmentShader: Qt.resolvedUrl("fluid_wave.frag.qsb")
            NumberAnimation on phase { running: hold.level > 0 && hold.level < 1; loops: Animation.Infinite; from: 0; to: Math.PI * 2; duration: 800 }
        }
        // the same words in the dark colour, only where the liquid is
        Item { width: parent.width * hold.level; height: parent.height; clip: true; visible: hold.level > 0.001; Face { ink: ScreenColors.onAccent } }
    }
    HoldLogic {
        id: hold
        anchors.fill: parent
        weight: root.weight; selected: root.selected
        restLevel: 0
        base: Math.max(0.2, (Config.options?.bars?.power?.hold ?? 650) / 1000 - 0.1)
        onHoldingChanged: if (holding && !fired) Ilya.Sounds.charge(); else Ilya.Sounds.chargeEnd()
        onFiredChanged: if (fired) { Ilya.Sounds.chargeEnd(); Ilya.Sounds.power("full") }
        onActivated: root.activated()
        onTapped: { root.told = true; untell.restart(); root.tapped() }
    }
    Timer { id: untell; interval: 1500; onTriggered: root.told = false }
}
