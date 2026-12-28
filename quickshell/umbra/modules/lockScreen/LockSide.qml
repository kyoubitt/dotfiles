import QtQuick
import Quickshell.Services.UPower
import qs.services
import qs.modules.common
import qs.modules.bars

// The lock panel's left side: the weather now, and the battery as its glass tank.
Column {
    id: root
    spacing: 26
    readonly property var dev: UPower.displayDevice
    readonly property bool battery: dev.ready && dev.isLaptopBattery
    readonly property bool plugged: battery && [UPowerDeviceState.FullyCharged, UPowerDeviceState.Charging, UPowerDeviceState.PendingCharge].includes(dev.state)
    function span(s: real): string { const h = Math.floor(s / 3600), m = Math.floor(s % 3600 / 60); return h > 0 ? h + " h " + m + " min" : Math.max(1, m) + " min" }

    Item {
        visible: Weather.enabled
        width: parent.width; height: 96
        BarIcon { id: sky; anchors.verticalCenter: parent.verticalCenter; name: Icons.getWeatherIcon(Weather.data.wCode, Weather.isNightNow()) ?? "cloud"; size: 76; fill: 1; color: BarStyle.accent }
        Column {
            x: 100; anchors.verticalCenter: parent.verticalCenter
            BarText { text: String(Weather.data.temp).replace(/[CF]$/, ""); font.pixelSize: BarStyle.px(42); font.weight: Font.Bold }
            BarText { visible: !!Weather.data.high; text: "High " + Weather.data.high + ", low " + Weather.data.low; color: BarStyle.subtext }
        }
    }
    Item {
        visible: root.battery
        width: parent.width; height: 96
        Item {
            width: 84; height: 84; anchors.verticalCenter: parent.verticalCenter
            Rectangle { anchors.fill: parent; radius: width / 2; color: BarStyle.card }
            Tank { anchors.fill: parent; level: root.battery ? root.dev.percentage : 0; moving: root.plugged && root.dev.state !== UPowerDeviceState.FullyCharged; tone: !root.plugged && level <= 0.15 ? BarStyle.danger : !root.plugged && level <= 0.3 ? BarStyle.warning : BarStyle.accent }
            GlassPane { anchors.fill: parent; radius: width / 2; bevel: 24; color: "transparent" }
        }
        Column {
            x: 100; anchors.verticalCenter: parent.verticalCenter
            BarText { text: Math.round((root.battery ? root.dev.percentage : 0) * 100) + "%"; font.pixelSize: BarStyle.px(30); font.weight: Font.Bold; font.features: { "tnum": 1 } }
            BarText { color: BarStyle.subtext; text: !root.battery ? "" : root.dev.state === UPowerDeviceState.FullyCharged ? "Full" : root.plugged ? (root.dev.timeToFull > 0 ? "Full in " + root.span(root.dev.timeToFull) : "Plugged in") : root.dev.timeToEmpty > 0 ? root.span(root.dev.timeToEmpty) + " left" : "On battery" }
        }
    }
}
