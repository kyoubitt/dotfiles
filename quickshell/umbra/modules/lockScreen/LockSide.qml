import QtQuick
import qs.services
import qs.modules.common
import qs.modules.bars

// The lock panel's left side: the weather with its next hours, and how the computer is doing.
Item {
    id: root
    property real go: 0
    readonly property var opts: Config.options?.bars?.lock
    readonly property bool sky: Weather.enabled && (opts?.weather ?? true)
    readonly property bool machine: opts?.system ?? true
    readonly property bool any: sky || machine
    readonly property int gap: 12
    readonly property int small: machine ? (sky ? Math.floor((height - upper.height - 2 * gap) / 2) : Math.floor((height - gap) / 2)) : 0

    // read only while they can be seen
    readonly property bool watching: machine && go > 0.05
    onWatchingChanged: if (watching) ResourceUsage.keepAlive(); else ResourceUsage.releaseKeepAlive()
    Component.onDestruction: if (watching) ResourceUsage.releaseKeepAlive()

    LockTile {
        id: upper
        go: root.go
        visible: root.sky; width: parent.width; height: root.machine ? 216 : parent.height
        readonly property var hours: (Weather.data.hourly ?? []).slice(0, 6)
        BarIcon { id: face; x: 20; y: 18; name: Icons.getWeatherIcon(Weather.data.wCode, Weather.isNightNow()) ?? "cloud"; size: 64; fill: 1; color: BarStyle.accent }
        BarText { id: temp; x: 100; y: 14; text: String(Weather.data.temp).replace(/[CF]$/, ""); font.pixelSize: BarStyle.px(42); font.weight: Font.Bold }
        BarText { visible: !!Weather.data.high; x: 102; y: 66; text: "High " + Weather.data.high + ", low " + Weather.data.low; color: BarStyle.subtext }
        BarText { anchors { right: parent.right; rightMargin: 20 } y: 28; width: 130; horizontalAlignment: Text.AlignRight; elide: Text.ElideRight; text: String(Weather.data.city ?? "").split(",")[0]; color: BarStyle.subtext }
        Row {
            x: 12; width: parent.width - 24; anchors { bottom: parent.bottom; bottomMargin: 14 }
            Repeater {
                model: upper.hours
                delegate: Column {
                    id: hour
                    required property var modelData
                    width: Math.floor((upper.width - 24) / Math.max(1, upper.hours.length)); spacing: 4
                    BarText { anchors.horizontalCenter: parent.horizontalCenter; text: String(hour.modelData.hour).padStart(2, "0"); color: BarStyle.subtext; font.pixelSize: BarStyle.px(12) }
                    BarIcon { anchors.horizontalCenter: parent.horizontalCenter; name: Icons.getWeatherIcon(hour.modelData.code, hour.modelData.hour >= 21 || hour.modelData.hour < 6) ?? "cloud"; size: 24; fill: 1; color: BarStyle.text }
                    BarText { anchors.horizontalCenter: parent.horizontalCenter; text: hour.modelData.temp + "°"; font.weight: Font.DemiBold }
                }
            }
        }
    }
    Grid {
        visible: root.machine
        y: root.sky ? upper.height + root.gap : 0
        columns: 2; spacing: root.gap
        Repeater {
            model: [{ i: "memory", t: "Processor", l: ResourceUsage.cpuUsage, v: "" }, { i: "memory_alt", t: "Memory", l: ResourceUsage.memoryUsedPercentage, v: "" },
                { i: "thermostat", t: "Heat", l: ResourceUsage.tempPercentage, v: Math.round(ResourceUsage.cpuTemp) + "°" }, { i: "hard_drive", t: "Disk", l: ResourceUsage.diskUsedPercentage, v: "" }]
            delegate: LockTile {
                id: cell
                required property var modelData
                required property int index
                go: root.go; turn: 1 + index
                width: Math.floor((root.width - root.gap) / 2); height: root.small
                StatRing { id: dial; x: 18; anchors.verticalCenter: parent.verticalCenter; height: size; size: 76; icon: cell.modelData.i; level: cell.modelData.l; value: "" }
                Column {
                    x: 108; anchors.verticalCenter: parent.verticalCenter
                    BarText { text: cell.modelData.v || Math.round(cell.modelData.l * 100) + "%"; font.pixelSize: BarStyle.px(20); font.weight: Font.Bold; font.features: { "tnum": 1 } }
                    BarText { text: cell.modelData.t; color: BarStyle.subtext; font.pixelSize: BarStyle.px(12) }
                }
            }
        }
    }
}
