import QtQuick
import qs.modules.bars

// A level tile: the fill rises behind the number. Used by the battery and system popups; an interactive one is dragged.
Item {
    id: root
    property string icon: ""
    property string value: ""
    property string caption: ""
    property real level: 0                    // 0..1
    property color tone: ThemeBackend.blue
    property bool lit: hover.containsMouse
    property bool interactive: false          // press and drag up or down to set the level, wheel steps it
    signal moved(real fraction)
    signal stepped(int direction)

    implicitWidth: 112
    implicitHeight: 160

    property real shown: 0
    Behavior on shown { NumberAnimation { duration: 500; easing.type: Easing.OutCubic } }
    onLevelChanged: shown = Math.max(0, Math.min(1, level))
    Component.onCompleted: shown = Math.max(0, Math.min(1, level))

    component Face: Item {
        property color ink
        property bool strong: false
        width: root.width; height: root.height
        BarIcon { x: 14; y: 14; name: root.icon; size: 24; fill: 1; color: parent.ink }
        BarText { x: 14; y: root.height - 56; text: root.value; font.pixelSize: 18; font.weight: Font.Bold; color: parent.ink }
        BarText { x: 14; y: root.height - 30; text: root.caption; font.pixelSize: 12; color: parent.ink; opacity: 0.7 }
    }

    Rectangle {
        anchors.fill: parent
        radius: BarStyle.radiusMedium
        color: root.lit && root.interactive ? BarStyle.cardHigh : BarStyle.card
        Behavior on color { ColorAnimation { duration: BarStyle.motionFast } }
    }
    Face { ink: BarStyle.text }
    // the same face in the ink that reads on the fill, uncovered by it
    Item {
        anchors.bottom: parent.bottom
        width: parent.width; height: root.height * root.shown
        clip: true
        Rectangle { y: parent.height - root.height; width: root.width; height: root.height; radius: BarStyle.radiusMedium; color: root.tone }
        Face { y: parent.height - root.height; ink: BarStyle.onAccent }
    }
    MouseArea {
        id: hover
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: root.interactive ? Qt.PointingHandCursor : Qt.ArrowCursor
        onPressed: m => { if (root.interactive) root.moved(Math.max(0, Math.min(1, 1 - m.y / height))) }
        onPositionChanged: m => { if (root.interactive && pressed) root.moved(Math.max(0, Math.min(1, 1 - m.y / height))) }
        onWheel: w => { if (root.interactive) root.stepped(w.angleDelta.y > 0 ? 1 : -1) }
    }
}
