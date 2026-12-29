import QtQuick
import qs.services
import qs.modules.common
import qs.modules.bars

// The left of the lock screen's panel: a card for the weather with its next hours, and four for the computer.
Item {
    id: root
    property bool awake: false
    readonly property var opts: Config.options?.bars?.lock
    readonly property bool sky: Weather.enabled && (opts?.weather ?? true)
    readonly property bool machine: opts?.system ?? true
    readonly property bool any: sky || machine
    readonly property int gap: 12

    // read only while they can be seen
    readonly property bool watching: machine && awake
    onWatchingChanged: if (watching) ResourceUsage.keepAlive(); else ResourceUsage.releaseKeepAlive()
    Component.onDestruction: if (watching) ResourceUsage.releaseKeepAlive()

    Rectangle {
        id: skyCard
        visible: root.sky; width: parent.width; height: root.machine ? 190 : parent.height; radius: BarStyle.radiusLarge; color: BarStyle.card
        Column {
            anchors.centerIn: parent; width: parent.width - 36; spacing: root.machine ? 12 : 40
            Item {
                width: parent.width; height: 70
                BarIcon { id: big; anchors.verticalCenter: parent.verticalCenter; name: Icons.getWeatherIcon(Weather.data.wCode, Weather.isNightNow()) ?? "cloud"; size: 64; fill: 1; color: BarStyle.accent }
                BarText { x: 78; anchors.verticalCenter: parent.verticalCenter; text: String(Weather.data.temp).replace(/[CF]$/, ""); font.pixelSize: BarStyle.px(50); font.weight: Font.Bold }
                Column {
                    anchors { right: parent.right; verticalCenter: parent.verticalCenter } spacing: 3
                    BarText { anchors.right: parent.right; width: Math.min(implicitWidth, 140); elide: Text.ElideRight; text: String(Weather.data.city ?? "").split(",")[0]; font.pixelSize: BarStyle.px(16); font.weight: Font.DemiBold }
                    BarText { visible: !!Weather.data.high; anchors.right: parent.right; text: String(Weather.data.low) + " to " + Weather.data.high; color: BarStyle.subtext; font.pixelSize: BarStyle.px(13) }
                }
            }
            Row {
                id: ahead
                readonly property var hours: (Weather.data.hourly ?? []).slice(0, 6)
                width: parent.width
                Repeater {
                    model: ahead.hours
                    delegate: Column {
                        id: hour
                        required property var modelData
                        width: Math.floor(ahead.width / Math.max(1, ahead.hours.length)); spacing: 4
                        BarText { anchors.horizontalCenter: parent.horizontalCenter; text: String(hour.modelData.hour).padStart(2, "0"); color: BarStyle.subtext; font.pixelSize: BarStyle.px(12) }
                        BarIcon { anchors.horizontalCenter: parent.horizontalCenter; name: Icons.getWeatherIcon(hour.modelData.code, hour.modelData.hour >= 21 || hour.modelData.hour < 6) ?? "cloud"; size: 24; fill: 1; color: BarStyle.text }
                        BarText { anchors.horizontalCenter: parent.horizontalCenter; text: hour.modelData.temp + "°"; font.pixelSize: BarStyle.px(14); font.weight: Font.Bold }
                    }
                }
            }
        }
    }
    Grid {
        visible: root.machine; anchors.bottom: parent.bottom; width: parent.width; columns: 2; spacing: root.gap
        readonly property real cellH: ((root.sky ? parent.height - skyCard.height - root.gap : parent.height) - root.gap) / 2
        id: cells
        Repeater {
            model: [{ i: "memory", t: "Processor", l: ResourceUsage.cpuUsage, v: "" }, { i: "memory_alt", t: "Memory", l: ResourceUsage.memoryUsedPercentage, v: "" },
                { i: "thermostat", t: "Heat", l: ResourceUsage.tempPercentage, v: Math.round(ResourceUsage.cpuTemp) + "°" }, { i: "hard_drive", t: "Disk", l: ResourceUsage.diskUsedPercentage, v: "" }]
            delegate: Rectangle {
                id: cell
                required property var modelData
                width: (cells.width - root.gap) / 2; height: cells.cellH; radius: BarStyle.radiusLarge; color: BarStyle.card
                StatRing { id: ring; x: 14; anchors.verticalCenter: parent.verticalCenter; anchors.verticalCenterOffset: 12; size: 78; stroke: 7; icon: cell.modelData.i; level: cell.modelData.l; value: "" }
                Column {
                    x: 102; anchors.verticalCenter: parent.verticalCenter
                    BarText { text: cell.modelData.v || Math.round(cell.modelData.l * 100) + "%"; font.pixelSize: BarStyle.px(24); font.weight: Font.Bold; font.features: { "tnum": 1 } }
                    BarText { text: cell.modelData.t; font.pixelSize: BarStyle.px(12); color: BarStyle.subtext }
                }
            }
        }
    }
}
