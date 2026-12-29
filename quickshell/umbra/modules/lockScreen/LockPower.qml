import QtQuick
import qs.services
import qs.modules.common
import qs.modules.bars
import qs.modules.sessionScreen
import qs.modules.bars.ilya as Ilya

// The button in the corner of the locked screen, after ilyamiro's (serpantinum, AGPL-3.0). It opens upwards; each line
// fills with liquid while it is held and acts when full.
Item {
    id: root
    property ShaderEffectSource backdrop
    property bool shown: false
    property bool open: false
    signal run(string kind)
    onShownChanged: if (!shown) open = false
    readonly property bool on: shown && (Config.options?.bars?.lock?.power ?? true)
    width: 300; height: 52
    opacity: on ? 1 : 0; visible: opacity > 0
    Behavior on opacity { NumberAnimation { duration: BarStyle.ms(220) } }
    property real out: open ? 1 : 0
    Behavior on out { NumberAnimation { duration: BarStyle.ms(root.open ? 220 : 120); easing.type: root.open ? Easing.OutBack : Easing.InCubic; easing.overshoot: 1.1 } }

    Item {
        id: sheet
        visible: root.out > 0.01; opacity: Math.min(1, root.out * 1.4)
        width: parent.width; height: Math.max(1, (lines.height + 20) * root.out); y: -height - 12; clip: true
        GlassPane { anchors.fill: parent; radius: BarStyle.radiusPane; backdrop: root.backdrop; frost: 7; color: Qt.alpha(BarStyle.surface, Math.min(0.75, BarStyle.glassTint)); origin: Qt.point(root.x, root.y + sheet.y) }
        Column {
            id: lines
            x: 10; y: 10; width: parent.width - 20; spacing: 6
            Repeater {
                model: [{ k: "sleep", i: "bedtime", t: "Sleep", w: 0.6 }, { k: "restart", i: "restart_alt", t: "Restart", w: 1.2 }, { k: "off", i: "power_settings_new", t: "Shut down", w: 1.6 }]
                delegate: Rectangle {
                    id: line
                    required property var modelData
                    readonly property color tone: modelData.k === "off" ? BarStyle.danger : BarStyle.accent
                    readonly property real level: hold.holding || hold.fired ? hold.level : 0
                    property bool told: false
                    width: parent.width; height: 52; radius: BarStyle.radiusLarge; color: hold.hovered ? BarStyle.cardHigh : BarStyle.card
                    ShaderEffect {
                        anchors.fill: parent; visible: line.level > 0.001
                        property real radius: line.radius
                        property real fillLevel: line.level
                        property real waveAmp: line.level < 0.99 ? 6 * Math.sin(line.level * Math.PI) : 0
                        property vector2d itemSize: Qt.vector2d(width, height)
                        property real phase: 0
                        property real vertical: 0
                        property color color1: Qt.darker(line.tone, 1.12)
                        property color color2: line.tone
                        property vector4d params: Qt.vector4d(1, 0, 0, 0)
                        fragmentShader: Qt.resolvedUrl("../sessionScreen/fluid_wave.frag.qsb")
                        NumberAnimation on phase { running: line.level > 0 && line.level < 1; loops: Animation.Infinite; from: 0; to: Math.PI * 2; duration: 800 }
                    }
                    BarIcon { x: 16; anchors.verticalCenter: parent.verticalCenter; name: line.modelData.i; size: 22; fill: 1; color: line.level > 0.15 ? BarStyle.inkOnAccent : line.modelData.k === "off" ? BarStyle.danger : BarStyle.text }
                    BarText { x: 52; anchors.verticalCenter: parent.verticalCenter; text: line.told ? "Keep holding" : line.modelData.t; font.weight: Font.DemiBold; color: line.level > 0.5 ? BarStyle.inkOnAccent : BarStyle.text }
                    HoldLogic { id: hold; onHoldingChanged: if (holding && !fired) Ilya.Sounds.charge(fillSeconds); else Ilya.Sounds.chargeEnd()
                        onFiredChanged: if (fired) { Ilya.Sounds.chargeEnd(); Ilya.Sounds.power("full") }
                        anchors.fill: parent; weight: line.modelData.w; base: Math.max(0.2, (Config.options?.bars?.power?.hold ?? 650) / 1000 - 0.1)
                        onTapped: { line.told = true; untell.restart() } onActivated: { root.run(line.modelData.k); again.restart() } }
                    Timer { id: untell; interval: 1500; onTriggered: line.told = false }
                    Timer { id: again; interval: 600; onTriggered: hold.reset() }
                }
            }
        }
    }
    Item {
        anchors.right: parent.right; width: 52; height: 52
        GlassPane { anchors.fill: parent; radius: 26; backdrop: root.backdrop; frost: 7; color: Qt.alpha(BarStyle.surface, Math.min(0.75, BarStyle.glassTint)); origin: Qt.point(root.x + root.width - 52, root.y) }
        BarHoverFill { anchors.fill: parent; radius: 26; hovered: over.hovered; pressed: press.pressed }
        BarIcon { anchors.centerIn: parent; name: root.open ? "close" : "power_settings_new"; size: 24; color: BarStyle.text }
        HoverHandler { id: over; cursorShape: Qt.PointingHandCursor }
        MouseArea { id: press; anchors.fill: parent; onClicked: root.open = !root.open }
    }
}
