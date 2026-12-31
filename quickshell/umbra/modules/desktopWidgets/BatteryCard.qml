import QtQuick
import qs.services
import qs.modules.bars

// What the battery holds, as a ring; without one, a plug.
CardFrame {
    id: root
    implicitWidth: 176; implicitHeight: 176
    function span(s: real): string { const h = Math.floor(s / 3600), m = Math.floor(s % 3600 / 60); return h > 0 ? h + " h " + m + " min" : m + " min" }
    Column {
        anchors.centerIn: parent; visible: !Battery.available; spacing: 4
        BarIcon { anchors.horizontalCenter: parent.horizontalCenter; name: "power"; fill: 1; size: 32; color: BarStyle.accent }
        BarText { anchors.horizontalCenter: parent.horizontalCenter; text: "On power"; font.pixelSize: BarStyle.px(14) }
        CardLabel { anchors.horizontalCenter: parent.horizontalCenter; text: "No battery" }
    }
    Item {
        anchors.fill: parent; visible: Battery.available
        Arc { anchors.horizontalCenter: parent.horizontalCenter; width: 112; height: 112; thick: 10; level: Battery.percentage; color: Battery.isLowAndNotCharging ? BarStyle.danger : BarStyle.accent
            CardFigure { anchors.centerIn: parent; text: Math.round(Battery.percentage * 100); unit: "%"; size: 32 } }
        CardLabel {
            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom }
            text: Battery.isCharging ? (Battery.timeToFull > 0 ? "Full in " + root.span(Battery.timeToFull) : "Charging") : Battery.isPluggedIn ? "Plugged in" : Battery.timeToEmpty > 0 ? root.span(Battery.timeToEmpty) + " left" : "On battery"
        }
    }
}
