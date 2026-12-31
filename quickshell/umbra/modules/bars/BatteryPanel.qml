import QtQuick
import Quickshell.Services.UPower
import Quickshell.Io
import qs

// The battery: how full, how long, how much it draws; then the power profile, its health, and what is using it.
Item {
    id: root
    readonly property real contentHeight: body.contentWantedHeight
    readonly property var dev: UPower.displayDevice
    readonly property bool ready: dev.ready && dev.isLaptopBattery
    readonly property real level: ready ? Math.max(0, Math.min(1, dev.percentage)) : 0
    readonly property bool full: dev.state === UPowerDeviceState.FullyCharged
    readonly property bool plugged: ready && (full || dev.state === UPowerDeviceState.Charging || dev.state === UPowerDeviceState.PendingCharge)
    readonly property real watts: ready ? Math.abs(dev.changeRate) : 0
    readonly property color tone: plugged ? BarStyle.accent : level <= 0.15 ? BarStyle.danger : level <= 0.3 ? BarStyle.warning : BarStyle.accent
    function span(s: real): string { const h = Math.floor(s / 3600), m = Math.floor(s % 3600 / 60); return h > 0 ? h + " h " + m + " min" : Math.max(1, m) + " min" }
    readonly property string headline: !ready ? "No battery" : full ? "Full" : dev.state === UPowerDeviceState.Charging ? (dev.timeToFull > 0 ? "Full in " + span(dev.timeToFull) : "Charging") : plugged ? "Plugged in" : dev.timeToEmpty > 0 ? span(dev.timeToEmpty) + " left" : "On battery"

    // wear from the kernel's own counters: UPower leaves the health out on some laptops (BAT0 or BAT1, charge or energy)
    readonly property string sys: "/sys/class/power_supply/" + (UPower.devices.values.find(d => d.isLaptopBattery)?.nativePath || "BAT0")
    component Fact: FileView { required property string name; path: root.sys + "/" + name; blockLoading: true; printErrors: false }
    Fact { id: cf; name: "charge_full" }
    Fact { id: cd; name: "charge_full_design" }
    Fact { id: ef; name: "energy_full" }
    Fact { id: ed; name: "energy_full_design" }
    Fact { id: cy; name: "cycle_count" }
    readonly property real now: parseFloat(cf.text()) || parseFloat(ef.text()) || 0
    readonly property real was: parseFloat(cd.text()) || parseFloat(ed.text()) || 0
    // cut, never rounded up: 100 % means the battery holds all it was built for
    readonly property real health: was > 0 ? Math.min(100, Math.floor(now / was * 1000) / 10) : dev.healthSupported ? Math.floor(dev.healthPercentage * 10) / 10 : 0
    readonly property bool wattHours: parseFloat(ef.text()) > 0
    function amount(n: real): string { return (Math.floor(n / 10000) / 100).toFixed(2) }
    readonly property int cycles: parseInt(cy.text()) || 0

    property real shown: 0
    Behavior on shown { NumberAnimation { duration: BarStyle.ms(700); easing.type: Easing.OutCubic } }
    onLevelChanged: shown = level
    Component.onCompleted: shown = level

    PanelBody {
        id: body
        gap: 14
        Item {
            width: parent.width; height: 148
            Item {
                id: tank
                width: 148; height: 148
                Rectangle { anchors.fill: parent; radius: width / 2; color: BarStyle.card }
                Tank { anchors.fill: parent; visible: root.ready; level: root.shown; tone: root.tone; stirred: root.plugged && !root.full }
                // the number twice: light over the glass, dark where the liquid is
                component Figure: Column {
                    property color ink
                    width: 148; topPadding: 74 - number.height / 2
                    BarText { id: number; anchors.horizontalCenter: parent.horizontalCenter; text: root.ready ? Math.round(root.shown * 100) : "–"; color: ink; font.pixelSize: BarStyle.px(50); font.weight: Font.Bold; font.features: { "tnum": 1 } }
                    BarIcon { anchors.horizontalCenter: parent.horizontalCenter; visible: root.plugged; name: "bolt"; size: 20; fill: 1; color: ink }
                }
                Figure { ink: BarStyle.text }
                Item {
                    anchors { left: parent.left; right: parent.right; bottom: parent.bottom } clip: true
                    height: root.ready ? Math.round(parent.height * root.shown) : 0
                    Figure { y: parent.height - 148; ink: BarStyle.inkOnAccent }
                }
            }
            Column {
                x: 168; anchors.verticalCenter: tank.verticalCenter; width: parent.width - x; spacing: 2
                BarText { width: parent.width; fontSizeMode: Text.HorizontalFit; minimumPixelSize: 15; text: root.headline; font.pixelSize: BarStyle.px(23); font.weight: Font.Bold }
                BarText { visible: root.watts >= 0.05; text: (root.plugged ? "Filling at " : "Using ") + root.watts.toFixed(1) + " W"; color: BarStyle.subtext }
                BarText { visible: root.health > 0; text: "Health " + root.health + "%"; color: BarStyle.subtext }
                BarText { visible: root.wattHours && root.was > 0; text: root.amount(root.now) + " of " + root.amount(root.was) + " Wh"; color: BarStyle.subtext }
                BarText { visible: root.cycles > 0; text: root.cycles + " cycles"; color: BarStyle.subtext }
            }
        }
        Segments {
            readonly property var names: ({ "power-saver": PowerProfile.PowerSaver, balanced: PowerProfile.Balanced, performance: PowerProfile.Performance })
            property string asked: ""
            items: [{ v: "power-saver", t: "Saver", i: "eco" }, { v: "balanced", t: "Balanced", i: "balance" }].concat(PowerProfiles.hasPerformanceProfile ? [{ v: "performance", t: "Fast", i: "speed" }] : [])
            value: asked !== "" ? asked : Object.keys(names).find(k => names[k] === PowerProfiles.profile)
            onPicked: v => { asked = v; PowerProfiles.profile = names[v]; setter.command = ["powerprofilesctl", "set", v]; setter.running = true }
            Process { id: setter }
            Connections { target: PowerProfiles; function onProfileChanged(): void { asked = "" } }
        }
        // the laptop holds Fast back by itself: say why, and what helps. The lap is no fault, so it is no warning either.
        Item {
            id: held
            readonly property bool lap: PowerProfiles.degradationReason === PerformanceDegradationReason.LapDetected
            readonly property bool hot: PowerProfiles.degradationReason === PerformanceDegradationReason.HighTemperature
            visible: (lap || hot) && PowerProfiles.profile === PowerProfile.Performance
            width: parent.width; height: 40
            BarIcon { x: 12; anchors.verticalCenter: parent.verticalCenter; name: held.hot ? "device_thermostat" : "laptop_chromebook"; size: 20; fill: 1; color: held.hot ? BarStyle.warning : BarStyle.subtext }
            Column {
                x: 46; width: parent.width - x; anchors.verticalCenter: parent.verticalCenter
                BarText { width: parent.width; elide: Text.ElideRight; text: held.hot ? "It is hot, so Fast is limited" : "On your lap, so Fast is limited"; font.weight: Font.DemiBold }
                BarText { width: parent.width; elide: Text.ElideRight; text: held.hot ? "Full speed is back when it cools down" : "Put it on a table for full speed"; font.pixelSize: BarStyle.px(12); color: BarStyle.subtext }
            }
        }
        PanelRow {
            icon: "monitoring"; title: "What is using it"
            onTapped: GlobalStates.barPopup = { kind: "sysmon", x: 0, tab: "", side: GlobalStates.barPopup?.side ?? "" }
            BarIcon { name: "chevron_right"; size: 18; color: BarStyle.subtext }
        }
    }
}
