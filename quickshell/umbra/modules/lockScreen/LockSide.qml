import QtQuick
import qs.services
import qs.modules.common
import qs.modules.bars

// The left panel of the lock screen: the weather with its next hours, and how the computer is doing in one row.
Item {
    id: root
    property bool awake: false
    readonly property var opts: Config.options?.bars?.lock
    readonly property bool sky: Weather.enabled && (opts?.weather ?? true)
    readonly property bool machine: opts?.system ?? true
    readonly property bool any: sky || machine

    // read only while they can be seen
    readonly property bool watching: machine && awake
    onWatchingChanged: if (watching) ResourceUsage.keepAlive(); else ResourceUsage.releaseKeepAlive()
    Component.onDestruction: if (watching) ResourceUsage.releaseKeepAlive()

    // spread over the height, so nothing is left over at the bottom
    readonly property int used: (sky ? now.height + ahead.height : 0) + (machine ? rings.height : 0)
    readonly property int parts: (sky ? 2 : 0) + (machine ? 1 : 0)
    readonly property int gap: Math.min(34, Math.floor((height - used) / Math.max(1, parts)))
    Column {
        anchors.verticalCenter: parent.verticalCenter; width: parent.width; spacing: root.gap
        Item {
            id: now
            visible: root.sky; width: parent.width; height: 84
            BarIcon { anchors.verticalCenter: parent.verticalCenter; name: Icons.getWeatherIcon(Weather.data.wCode, Weather.isNightNow()) ?? "cloud"; size: 76; fill: 1; color: BarStyle.accent }
            BarText { x: 92; y: -4; text: String(Weather.data.temp).replace(/[CF]$/, ""); font.pixelSize: BarStyle.px(54); font.weight: Font.Bold }
            BarText { visible: !!Weather.data.high; x: 94; y: 62; width: parent.width - x; elide: Text.ElideRight; font.pixelSize: BarStyle.px(14); font.weight: Font.Medium; color: BarStyle.subtext
                text: "High " + Weather.data.high + ", low " + Weather.data.low }
            BarText { anchors.right: parent.right; y: 18; width: 120; horizontalAlignment: Text.AlignRight; elide: Text.ElideRight; text: String(Weather.data.city ?? "").split(",")[0]; font.pixelSize: BarStyle.px(15); font.weight: Font.DemiBold }
        }
        Row {
            id: ahead
            readonly property var hours: (Weather.data.hourly ?? []).slice(0, 6)
            visible: root.sky; height: 82
            Repeater {
                model: ahead.hours
                delegate: Column {
                    id: hour
                    required property var modelData
                    width: Math.floor(root.width / Math.max(1, ahead.hours.length)); spacing: 6
                    BarText { anchors.horizontalCenter: parent.horizontalCenter; text: String(hour.modelData.hour).padStart(2, "0"); color: BarStyle.subtext; font.pixelSize: BarStyle.px(13) }
                    BarIcon { anchors.horizontalCenter: parent.horizontalCenter; name: Icons.getWeatherIcon(hour.modelData.code, hour.modelData.hour >= 21 || hour.modelData.hour < 6) ?? "cloud"; size: 28; fill: 1; color: BarStyle.text }
                    BarText { anchors.horizontalCenter: parent.horizontalCenter; text: hour.modelData.temp + "°"; font.pixelSize: BarStyle.px(15); font.weight: Font.Bold }
                }
            }
        }
        Row {
            id: rings
            visible: root.machine; height: 96
            Repeater {
                model: [{ i: "memory", t: "Processor", l: ResourceUsage.cpuUsage, v: "" }, { i: "memory_alt", t: "Memory", l: ResourceUsage.memoryUsedPercentage, v: "" },
                    { i: "thermostat", t: "Heat", l: ResourceUsage.tempPercentage, v: Math.round(ResourceUsage.cpuTemp) + "°" }, { i: "hard_drive", t: "Disk", l: ResourceUsage.diskUsedPercentage, v: "" }]
                delegate: Item {
                    id: cell
                    required property var modelData
                    width: Math.floor(root.width / 4); height: 96
                    StatRing { anchors.horizontalCenter: parent.horizontalCenter; size: 56; stroke: 5; icon: cell.modelData.i; level: cell.modelData.l; value: cell.modelData.v || Math.round(cell.modelData.l * 100) + "%" }
                    BarText { anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom } text: cell.modelData.t; font.pixelSize: BarStyle.px(12); color: BarStyle.subtext }
                }
            }
        }
    }
}
