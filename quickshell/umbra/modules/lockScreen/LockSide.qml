import QtQuick
import qs.services
import qs.modules.common
import qs.modules.bars

// A side of the lock screen's panel: a card for the weather with its next hours, four for the computer, or both.
Item {
    id: root
    property bool awake: false
    readonly property var opts: Config.options?.bars?.lock
    property string only: ""                  // "sky", "machine" or both
    readonly property bool sky: only !== "machine" && Weather.enabled && (opts?.weather ?? true)
    readonly property bool machine: only !== "sky" && (opts?.system ?? true)
    readonly property bool any: sky || machine
    readonly property int gap: 8

    // read only while they can be seen
    readonly property bool watching: machine && awake
    onWatchingChanged: if (watching) ResourceUsage.keepAlive(); else ResourceUsage.releaseKeepAlive()
    Component.onDestruction: if (watching) ResourceUsage.releaseKeepAlive()

    Rectangle {
        id: skyCard
        visible: root.sky; width: parent.width; height: root.machine ? 190 : parent.height; radius: BarStyle.radiusLarge; color: BarStyle.card
        Column {
            anchors.centerIn: parent; width: parent.width - 36; spacing: root.machine ? 14 : 26
            Item {
                width: parent.width; height: 70
                BarIcon { id: big; anchors.verticalCenter: parent.verticalCenter; name: Weather.icon(Weather.data.wCode, Weather.isNightNow()); size: 64; fill: 1; color: BarStyle.accent }
                BarText { x: 78; anchors.verticalCenter: parent.verticalCenter; text: String(Weather.data.temp).replace(/[CF]$/, ""); font.pixelSize: BarStyle.px(50); font.weight: Font.Bold }
                Column {
                    anchors { right: parent.right; verticalCenter: parent.verticalCenter } spacing: 3
                    BarText { anchors.right: parent.right; width: Math.min(implicitWidth, 140); elide: Text.ElideRight; text: String(Weather.data.city ?? "").split(",")[0]; font.pixelSize: BarStyle.px(16); font.weight: Font.DemiBold }
                    BarText { visible: !!Weather.data.high; anchors.right: parent.right; text: String(Weather.data.low) + " to " + Weather.data.high; color: BarStyle.subtext; font.pixelSize: BarStyle.px(13) }
                }
            }
            // with the card to itself there is room for how it feels outside
            Grid {
                visible: !root.machine; width: parent.width; columns: 2; spacing: 8
                Repeater {
                    model: [{ i: "device_thermostat", t: "Feels like", v: String(Weather.data.tempFeelsLike).replace(/[CF]$/, "") }, { i: "rainy", t: "Rain", v: (ahead.hours[0]?.rain ?? 0) + "%" }, { i: "air", t: "Wind", v: Weather.data.wind }, { i: "water_drop", t: "Humidity", v: Weather.data.humidity }]
                    delegate: Rectangle {
                        id: fact
                        required property var modelData
                        width: (parent.width - 8) / 2; height: 54; radius: BarStyle.radiusMedium; color: BarStyle.card
                        BarIcon { x: 12; anchors.verticalCenter: parent.verticalCenter; name: fact.modelData.i; size: 22; fill: 1; color: BarStyle.accent }
                        Column {
                            x: 44; width: parent.width - x - 8; anchors.verticalCenter: parent.verticalCenter
                            BarText { width: parent.width; elide: Text.ElideRight; text: String(fact.modelData.v ?? ""); font.pixelSize: BarStyle.px(14); font.weight: Font.Bold }
                            BarText { text: fact.modelData.t; color: BarStyle.subtext; font.pixelSize: BarStyle.px(12) }
                        }
                    }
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
                        BarIcon { anchors.horizontalCenter: parent.horizontalCenter; name: Weather.icon(hour.modelData.code, hour.modelData.hour >= 21 || hour.modelData.hour < 6); size: 24; fill: 1; color: BarStyle.text }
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
                StatRing { id: ring; anchors.horizontalCenter: parent.horizontalCenter; y: Math.round((cell.height - size) / 2) + 6; size: Math.min(128, cell.height - 28); stroke: 8; big: true; icon: cell.modelData.i; level: cell.modelData.l; label: cell.modelData.t; value: cell.modelData.v || Math.round(cell.modelData.l * 100) + "%" }
            }
        }
    }
}
