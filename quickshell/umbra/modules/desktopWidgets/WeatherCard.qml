import QtQuick
import qs.services
import qs.modules.common
import qs.modules.bars

// The sky now, under a breath of its own light, with today's low and high.
CardFrame {
    id: root
    implicitWidth: 176; implicitHeight: 176
    readonly property var now: Weather.data
    readonly property var today: (now.daily ?? [])[0] ?? null
    Rectangle {
        anchors { fill: parent; margins: -root.pad } visible: !root.bare; radius: BarStyle.radiusPane
        gradient: Gradient { GradientStop { position: 0; color: Qt.alpha(BarStyle.accent, 0.3) } GradientStop { position: 1; color: Qt.alpha(BarStyle.accent, 0.03) } }
    }
    CardFigure { y: -2; text: root.now.temp; size: 42 }
    CardLabel { anchors { right: parent.right; left: parent.left; bottom: icon.bottom; leftMargin: 30 } visible: Config.options?.desktopWidgets?.showWeatherCity ?? false; horizontalAlignment: Text.AlignRight; elide: Text.ElideRight; text: Weather.visibleCity }
    BarIcon { id: icon; anchors { bottom: sky.top; bottomMargin: 1 } name: Weather.icon(root.now.wCode, Weather.isNightNow()); size: 20; fill: 1; color: BarStyle.accent }
    BarText { id: sky; anchors { left: parent.left; right: parent.right; bottom: range.top } elide: Text.ElideRight; text: Weather.kind(root.now.wCode).name }
    CardLabel { id: range; anchors.bottom: parent.bottom; text: root.today ? Weather.degrees(root.today.low) + "° to " + Weather.degrees(root.today.high) + "°" : "Feels like " + root.now.tempFeelsLike }
}
