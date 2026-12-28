import QtQuick
import "ilya" as Ilya

// A switch of glass: a drop slides along the track, stretching on the way, and the track fills with the accent.
Item {
    id: root

    property bool checked: false
    signal toggled()

    implicitWidth: 46; implicitHeight: 28
    width: implicitWidth; height: implicitHeight

    Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: root.checked ? BarStyle.accent : BarStyle.cardHigh
        Behavior on color { ColorAnimation { duration: BarStyle.motionNormal } }
    }
    GlassPane { anchors.fill: parent; radius: height / 2; color: "transparent"; bevel: 10 }
    Rectangle {
        property real l: root.checked ? root.width - 25 : 3
        property real r: root.checked ? root.width - 3 : 25
        Behavior on l { NumberAnimation { duration: BarStyle.ms(root.checked ? 300 : 170); easing.type: Easing.OutCubic } }
        Behavior on r { NumberAnimation { duration: BarStyle.ms(root.checked ? 170 : 300); easing.type: Easing.OutCubic } }
        property real squash: ma.pressed ? 2 : 0
        Behavior on squash { NumberAnimation { duration: BarStyle.motionFast } }
        x: l; width: r - l; height: 22 - squash; radius: height / 2
        anchors.verticalCenter: parent.verticalCenter
        color: root.checked ? BarStyle.onAccent : BarStyle.text
        Behavior on color { ColorAnimation { duration: BarStyle.motionNormal } }
    }
    HoverHandler { cursorShape: Qt.PointingHandCursor }
    MouseArea { id: ma; anchors.fill: parent; onClicked: { Ilya.Sounds.playSfx("reusables/toggle/sfx.wav", 0.7); root.toggled() } }
}
