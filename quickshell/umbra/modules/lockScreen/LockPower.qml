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
    width: 320; height: 48
    opacity: on ? 1 : 0; visible: opacity > 0
    Behavior on opacity { NumberAnimation { duration: 400; easing.type: Easing.OutCubic } }
    property real out: open ? 1 : 0
    Behavior on out { NumberAnimation { duration: BarStyle.ms(root.open ? 340 : 160); easing.type: root.open ? Easing.OutBack : Easing.InCubic; easing.overshoot: 1.15 } }

    Item {
        id: sheet
        visible: root.out > 0.01; opacity: Math.min(1, root.out * 1.4)
        width: parent.width; height: Math.max(1, (lines.height + 24) * root.out); y: -height - 16; clip: true
        GlassPane { anchors.fill: parent; radius: BarStyle.radiusPane; backdrop: root.backdrop; frost: 7; color: Qt.alpha(BarStyle.surface, Math.min(0.75, BarStyle.glassTint)); origin: Qt.point(root.x, root.y + sheet.y) }
        Column {
            id: lines
            x: 12; y: 12; width: parent.width - 24; spacing: 8
            Repeater {
                model: [{ k: "sleep", i: "bedtime", t: "Sleep", w: 2 }, { k: "restart", i: "restart_alt", t: "Restart", w: 2.2 }, { k: "off", i: "power_settings_new", t: "Shut down", w: 3.6 }]
                delegate: Rectangle {
                    id: line
                    required property var modelData
                    readonly property color tone: modelData.k === "off" ? BarStyle.danger : BarStyle.accent
                    readonly property real level: hold.holding || hold.fired ? hold.level : 0
                    property bool told: false
                    width: parent.width; height: 56; radius: BarStyle.radiusMedium; color: hold.hovered ? BarStyle.cardHigh : BarStyle.card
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
                    Row {
                        anchors.centerIn: parent; spacing: 12
                        readonly property color ink: line.level > 0.55 ? BarStyle.inkOnAccent : line.tone
                        BarIcon { anchors.verticalCenter: parent.verticalCenter; name: line.modelData.i; size: 22; fill: 1; color: parent.ink }
                        BarText { anchors.verticalCenter: parent.verticalCenter; text: line.told ? "Keep holding" : line.modelData.t; font.pixelSize: 16; font.weight: Font.Bold; color: parent.ink }
                    }
                    HoldLogic { id: hold; onHoldingChanged: if (holding && !fired) Ilya.Sounds.charge(); else Ilya.Sounds.chargeEnd()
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
        anchors.right: parent.right; width: 48; height: 48
        GlassPane { anchors.fill: parent; radius: BarStyle.radiusMedium; backdrop: root.backdrop; frost: 7; color: Qt.alpha(BarStyle.surface, Math.min(0.75, BarStyle.glassTint)); origin: Qt.point(root.x + root.width - 48, root.y) }
        BarHoverFill { anchors.fill: parent; radius: BarStyle.radiusMedium; hovered: over.hovered; pressed: press.pressed }
        BarIcon { anchors.centerIn: parent; name: root.open ? "close" : "power_settings_new"; size: 22; color: BarStyle.text }
        HoverHandler { id: over; cursorShape: Qt.PointingHandCursor }
        MouseArea { id: press; anchors.fill: parent; onClicked: root.open = !root.open }
    }
}
