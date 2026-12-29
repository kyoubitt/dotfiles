import QtQuick
import Quickshell.Services.UPower
import qs.services
import qs.modules.common
import qs.modules.bars

// The line at the foot of the locked screen: weather, battery, how many messages.
Row {
    id: root
    spacing: 26
    readonly property var dev: UPower.displayDevice
    readonly property bool battery: dev.ready && dev.isLaptopBattery
    readonly property bool plugged: battery && [UPowerDeviceState.FullyCharged, UPowerDeviceState.Charging, UPowerDeviceState.PendingCharge].includes(dev.state)
    readonly property int count: (Config.options?.lock?.showNotifications ?? true) ? (Notifications.revision, Notifications.list.length) : 0
    component Bit: Row {
        property string icon
        property string text
        spacing: 8
        LockIcon { anchors.verticalCenter: parent.verticalCenter; text: parent.icon; iconSize: 20; fill: 1; color: "#ffffff" }
        LockText { anchors.verticalCenter: parent.verticalCenter; text: parent.text; font.pixelSize: 15; font.weight: Font.Medium; color: "#ffffff" }
    }
    Bit { visible: Weather.enabled; icon: Icons.getWeatherIcon(Weather.data.wCode, Weather.isNightNow()) ?? "cloud"; text: String(Weather.data.temp).replace(/[CF]$/, "") }
    Bit { visible: root.battery; icon: root.plugged ? "battery_charging_full" : root.dev.percentage < 0.2 ? "battery_alert" : "battery_full"; text: Math.round((root.battery ? root.dev.percentage : 0) * 100) + "%" }
    Bit { visible: root.count > 0; icon: "notifications"; text: root.count === 1 ? "1 message" : root.count + " messages" }
}
