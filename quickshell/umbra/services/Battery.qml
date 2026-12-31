pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Services.UPower
import qs.modules.common

// The laptop's battery, and a word when it runs low, is nearly gone or is full. At the very end the computer goes to sleep.
Singleton {
    id: root

    readonly property var cell: UPower.displayDevice
    readonly property var options: Config.options?.battery ?? null
    readonly property bool available: cell?.isLaptopBattery ?? false
    readonly property real percentage: cell?.percentage ?? 1
    readonly property bool isCharging: cell?.state === UPowerDeviceState.Charging
    readonly property bool isPluggedIn: isCharging || cell?.state === UPowerDeviceState.PendingCharge
    readonly property real timeToEmpty: cell?.timeToEmpty ?? 0
    readonly property real timeToFull: cell?.timeToFull ?? 0
    readonly property bool isLowAndNotCharging: under(options?.low ?? 20)
    function under(percent: real): bool { return available && !isCharging && percentage <= percent / 100 }

    readonly property bool nearlyGone: under(options?.critical ?? 5)
    readonly property bool gone: (options?.automaticSuspend ?? false) && under(options?.suspend ?? 3)
    readonly property bool full: available && isCharging && percentage >= (options?.full ?? 101) / 100
    onIsLowAndNotChargingChanged: if (isLowAndNotCharging) tell("Low battery", "Consider plugging in your device", "dialog-warning", true)
    onNearlyGoneChanged: if (nearlyGone) tell("Critically low battery", options?.automaticSuspend ? `Please charge! It goes to sleep at ${options.suspend}%` : "Please charge!", "suspend-error", true)
    onFullChanged: if (full) tell("Battery full", "Please unplug the charger", "complete", false)
    onIsPluggedInChanged: if (available) chime(isPluggedIn ? "power-plug" : "power-unplug")
    onGoneChanged: if (gone) Quickshell.execDetached(["sh", "-c", "systemctl suspend || loginctl suspend"])

    function chime(name: string): void { if (Config.options?.sounds?.battery ?? false) Audio.playSystemSound(name) }
    function tell(title: string, words: string, sound: string, urgent: bool): void {
        Quickshell.execDetached(["notify-send", "-a", "Shell", "-u", urgent ? "critical" : "normal", "-h", "int:transient:1", title, words])
        chime(sound)
    }
}
