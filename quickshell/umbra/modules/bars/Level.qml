import QtQuick
import Quickshell.Widgets
import "ilya" as Ilya

// The panels' slider: a thick bar of the same liquid as the volume pop-up. Its icon mutes, the rest follows the pointer
// exactly. While it is dragged the pointer decides; the service catches up on its own time.
Item {
    id: root
    property real value: 0
    property string icon: ""
    property string image: ""
    property string label: ""                 // a name after the icon
    property bool off: false                  // muted: the liquid goes grey
    property int thick: 46
    signal moved(real v)
    signal iconTapped()
    width: parent?.width ?? 300; height: thick
    Roll { id: roll; value: root.value; onMoved: v => root.moved(v) }

    property real local: 0
    property bool holding: false
    readonly property real goal: Math.max(0, Math.min(1, holding ? local : roll.shown))
    property real shown: goal
    Behavior on shown { enabled: !area.pressed; NumberAnimation { duration: BarStyle.ms(160); easing.type: Easing.OutCubic } }
    Timer { id: release; interval: 350; onTriggered: root.holding = false }
    property bool pending: false
    FrameAnimation { running: root.pending; onTriggered: { root.pending = false; root.moved(root.local) } }

    // a change makes it slosh and come to rest; nothing is drawn while it rests
    property real slosh: 0
    property real clock: 0
    property bool born: false
    Component.onCompleted: born = true
    onGoalChanged: if (born && BarStyle.motion !== "off") still.restart()
    NumberAnimation { id: still; target: root; property: "slosh"; from: 1; to: 0; duration: BarStyle.ms(900); easing.type: Easing.OutCubic }
    FrameAnimation { running: root.visible && root.slosh > 0; onTriggered: root.clock += Math.min(0.05, frameTime) }

    readonly property color tone: off ? Qt.hsva(0, 0, BarStyle.accent.hsvValue, 1) : Qt.hsva(BarStyle.accent.hsvHue, Math.min(1, BarStyle.accent.hsvSaturation * 1.45), BarStyle.accent.hsvValue, 1)
    scale: area.pressed ? 0.985 : 1
    Behavior on scale { NumberAnimation { duration: BarStyle.motionFast; easing.type: Easing.OutCubic } }

    Rectangle { anchors.fill: parent; radius: height / 2; color: thov.hovered ? BarStyle.cardHigh : BarStyle.card; Behavior on color { ColorAnimation { duration: BarStyle.motionFast } } }
    ShaderEffect {
        anchors.fill: parent
        property vector2d itemSize: Qt.vector2d(width, height)
        // the words lie on it: deep under light ones, pale under dark ones
        property color toneA: BarStyle.pale ? Qt.hsva(root.tone.hsvHue, root.tone.hsvSaturation * 0.5, 0.84, 1) : Qt.hsva(root.tone.hsvHue, root.tone.hsvSaturation, root.tone.hsvValue * 0.68, 1)
        property color toneB: BarStyle.pale ? Qt.hsva(root.tone.hsvHue, root.tone.hsvSaturation * 0.55, 0.83, 1) : Qt.hsva(root.tone.hsvHue, root.tone.hsvSaturation, root.tone.hsvValue * 0.72, 1)
        property vector4d params: Qt.vector4d(root.shown, 0.6 + 3.2 * root.slosh, root.clock, height / 2)
        property vector4d more: Qt.vector4d(0, 0.95, 0, 0)
        fragmentShader: Qt.resolvedUrl("shaders/liquid.frag.qsb")
    }
    HoverHandler { id: thov; cursorShape: Qt.PointingHandCursor }
    MouseArea {
        id: area
        anchors.fill: parent; preventStealing: true
        function put(x: real): void { root.local = Math.max(0, Math.min(1, x / width)); root.holding = true; root.pending = true; const s = Math.round(root.local * 20); if (s !== step) { step = s; Ilya.Sounds.tap("step") } }
        property int step: -1
        onPressed: m => { release.stop(); put(m.x) }
        onPositionChanged: m => { if (pressed) put(m.x) }
        onReleased: release.restart()
        onCanceled: release.restart()
    }
    Item {
        id: head
        width: root.thick + 4; height: parent.height
        BarHoverFill { anchors.centerIn: parent; width: root.thick - 10; height: width; radius: width / 2; hovered: ihov.hovered; pressed: ima.pressed }
        BarIcon { anchors.centerIn: parent; visible: root.image === ""; name: root.icon; size: 22; fill: 1; color: BarStyle.text }
        IconImage { anchors.centerIn: parent; visible: root.image !== ""; implicitSize: 24; source: root.image; opacity: root.off ? 0.45 : 1; asynchronous: true }
        HoverHandler { id: ihov; cursorShape: Qt.PointingHandCursor }
        MouseArea { id: ima; anchors.fill: parent; onClicked: { Ilya.Sounds.tap("press"); root.iconTapped() } }
    }
    BarText { visible: root.label !== ""; x: head.width + 2; anchors.verticalCenter: parent.verticalCenter; width: root.width - x - 64; elide: Text.ElideRight; text: root.label; font.pixelSize: BarStyle.px(14); font.weight: Font.DemiBold }
    MouseArea { anchors.fill: parent; acceptedButtons: Qt.NoButton; onWheel: w => roll.wheel(w) }
    RollingNumber { anchors { right: parent.right; rightMargin: 18; verticalCenter: parent.verticalCenter } value: Math.round(root.goal * 100); pixelSize: BarStyle.px(16); weight: Font.Bold; color: BarStyle.text }
}
