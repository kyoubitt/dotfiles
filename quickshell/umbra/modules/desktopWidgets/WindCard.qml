import QtQuick
import qs.services
import qs.modules.bars

// How hard the wind blows, and a compass whose mark shows where it goes.
CardFrame {
    id: root
    implicitWidth: 176; implicitHeight: 176
    readonly property var speed: String(Weather.data.wind ?? "0 km/h").split(" ")
    readonly property string from: String(Weather.data.windDir ?? "N")
    readonly property real angle: Math.max(0, ["N", "NNE", "NE", "ENE", "E", "ESE", "SE", "SSE", "S", "SSW", "SW", "WSW", "W", "WNW", "NW", "NNW"].indexOf(from)) * 22.5
    CardHead { icon: "air"; text: "Wind" }
    CardFigure { y: 36; text: root.speed[0]; size: 42 }
    CardLabel { y: 92; text: root.speed.slice(1).join(" "); font.pixelSize: BarStyle.px(13) }
    Rectangle {
        anchors.right: parent.right; y: 40; width: 64; height: 64; radius: 32; color: BarStyle.card
        BarText { anchors.centerIn: parent; text: root.from; font.pixelSize: BarStyle.px(12) }
        Item {
            anchors.fill: parent; rotation: root.angle + 180
            Behavior on rotation { RotationAnimation { duration: BarStyle.ms(500); direction: RotationAnimation.Shortest; easing.type: Easing.OutCubic } }
            Rectangle { anchors.horizontalCenter: parent.horizontalCenter; y: 4; width: 5; height: 13; radius: 2.5; color: BarStyle.accent }
        }
    }
}
