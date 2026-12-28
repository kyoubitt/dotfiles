import QtQuick
import Quickshell.Widgets

// The panels' slider: an icon that can be pressed (mute), a slim track that follows the pointer exactly, the number at
// the end. While it is dragged the pointer decides; the service catches up on its own time.
Item {
    id: root
    property real value: 0
    property string icon: ""
    property string image: ""
    property string label: ""                 // a name between the icon and the track
    property int lead: 44                     // where the track or the name starts; the icon is in the middle of what is before it
    property bool off: false                  // muted: the fill goes grey
    property color tone: BarStyle.accent
    signal moved(real v)
    signal iconTapped()
    width: parent?.width ?? 300; height: 40
    Roll { id: roll; value: root.value; onMoved: v => root.moved(v) }

    property real local: 0
    property bool holding: false
    readonly property real goal: Math.max(0, Math.min(1, holding ? local : roll.shown))
    property real shown: goal
    Behavior on shown { enabled: !area.pressed; NumberAnimation { duration: BarStyle.ms(110); easing.type: Easing.OutCubic } }
    Timer { id: release; interval: 350; onTriggered: root.holding = false }
    property bool pending: false
    FrameAnimation { running: root.pending; onTriggered: { root.pending = false; root.moved(root.local) } }

    Item {
        id: head
        width: root.lead; height: parent.height
        BarHoverFill { anchors.centerIn: parent; width: 34; height: 34; radius: 17; hovered: ihov.hovered; pressed: ima.pressed }
        BarIcon { anchors.centerIn: parent; visible: root.image === ""; name: root.icon; size: 20; fill: 1; color: root.off ? BarStyle.faint : BarStyle.text }
        IconImage { anchors.centerIn: parent; visible: root.image !== ""; implicitSize: 22; source: root.image; opacity: root.off ? 0.45 : 1; asynchronous: true }
        HoverHandler { id: ihov; cursorShape: Qt.PointingHandCursor }
        MouseArea { id: ima; anchors.fill: parent; onClicked: root.iconTapped() }
    }
    BarText { id: name; visible: root.label !== ""; x: root.lead; anchors.verticalCenter: parent.verticalCenter; width: visible ? 96 : 0; elide: Text.ElideRight; text: root.label }
    Item {
        id: track
        x: root.lead + (name.visible ? 104 : 2); width: root.width - x - 44; height: parent.height
        readonly property real edge: Math.round(width * root.shown)
        Rectangle { anchors.verticalCenter: parent.verticalCenter; x: track.edge + 5; width: Math.max(0, parent.width - x); height: 8; radius: 4; color: BarStyle.cardHigh }
        Rectangle { anchors.verticalCenter: parent.verticalCenter; width: Math.max(0, track.edge - 5); height: 8; radius: 4; color: root.off ? BarStyle.faint : root.tone; Behavior on color { ColorAnimation { duration: BarStyle.motionFast } } }
        Rectangle {
            anchors.verticalCenter: parent.verticalCenter; x: track.edge - 2; width: 4; radius: 2; height: area.pressed || thov.hovered ? 24 : 18
            color: root.off ? BarStyle.subtext : root.tone
            Behavior on height { NumberAnimation { duration: BarStyle.motionFast; easing.type: Easing.OutCubic } }
        }
        HoverHandler { id: thov; cursorShape: Qt.PointingHandCursor }
    }
    MouseArea {
        id: area
        x: track.x - 8; width: track.width + 16; height: parent.height; preventStealing: true
        function put(x: real): void { root.local = Math.max(0, Math.min(1, (x - 8) / track.width)); root.holding = true; root.pending = true }
        onPressed: m => { release.stop(); put(m.x) }
        onPositionChanged: m => { if (pressed) put(m.x) }
        onReleased: release.restart()
        onCanceled: release.restart()
    }
    MouseArea { anchors.fill: parent; acceptedButtons: Qt.NoButton; onWheel: w => roll.wheel(w) }
    RollingNumber { anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter } value: Math.round(root.goal * 100); color: root.off ? BarStyle.faint : BarStyle.subtext }
}
