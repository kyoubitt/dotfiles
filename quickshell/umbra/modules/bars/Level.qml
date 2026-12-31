import QtQuick
import Quickshell.Widgets
import qs.services
import "ilya" as Ilya

// The panels' slider: the same thin line as the volume pop-up, with its icon before it and the number after. The icon mutes;
// the whole height beside it takes the pointer or a finger, not just the line. While it is dragged the pointer decides; the
// service catches up on its own time.
Item {
    id: root
    property real value: 0
    property string icon: ""
    property string image: ""
    property string label: ""                 // a name after the icon
    property bool off: false                  // muted: the line goes grey
    property int thick: 46
    signal moved(real v)
    signal iconTapped()
    width: parent?.width ?? 300; height: thick
    Roll { id: roll; value: root.value; onMoved: v => root.moved(v) }

    property real local: 0
    property bool holding: false
    readonly property real goal: Math.max(0, Math.min(1, holding ? local : roll.shown))
    property real shown: goal
    Behavior on shown { enabled: !area.pressed && LevelKeys.kind === ""; NumberAnimation { duration: BarStyle.ms(160); easing.type: Easing.OutCubic } }
    Timer { id: release; interval: 350; onTriggered: root.holding = false }
    property bool pending: false
    FrameAnimation { running: root.pending; onTriggered: { root.pending = false; root.moved(root.local) } }

    Item {
        id: track
        readonly property bool lit: thov.hovered || area.pressed
        x: head.width + 6; y: root.label === "" ? (root.height - height) / 2 : root.height - 14
        width: root.width - x - (root.label === "" ? 58 : 14); height: 6
        Rectangle { anchors.fill: parent; radius: 3; color: BarStyle.track }
        Rectangle { width: track.width * root.shown; height: 6; radius: 3; color: root.off ? BarStyle.faint : track.lit ? BarStyle.accent : BarStyle.text }
        Rectangle {
            property real size: area.pressed ? 18 : 14
            visible: track.lit; width: size; height: size; radius: size / 2; color: BarStyle.text
            x: track.width * root.shown - width / 2; anchors.verticalCenter: parent.verticalCenter
            Behavior on size { NumberAnimation { duration: BarStyle.motionFast; easing.type: BarStyle.settle } }
        }
    }
    HoverHandler { id: thov; cursorShape: Qt.PointingHandCursor }
    MouseArea {
        id: area
        width: track.x + track.width + 10; height: parent.height; preventStealing: true        // not the number: a press there is no 100 %
        function put(x: real): void { root.local = Math.max(0, Math.min(1, (x - track.x) / track.width)); root.holding = true; root.pending = true; const s = Math.round(root.local * 20); if (s !== step) { step = s; Ilya.Sounds.tap("step") } }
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
    BarText { visible: root.label !== ""; x: track.x; y: 4; width: root.width - x - 64; elide: Text.ElideRight; text: root.label; font.pixelSize: BarStyle.px(14); font.weight: Font.DemiBold }
    MouseArea { anchors.fill: parent; acceptedButtons: Qt.NoButton; onWheel: w => roll.wheel(w) }
    RollingNumber { anchors.right: parent.right; anchors.rightMargin: 14; y: root.label === "" ? (root.height - height) / 2 : 3; counting: area.pressed || LevelKeys.kind !== ""; value: Math.round(root.goal * 100); pixelSize: BarStyle.px(16); weight: Font.Bold; color: BarStyle.text }
}
