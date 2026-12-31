pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs
import qs.modules.common

// The clock, in the words the settings ask for.
Singleton {
    readonly property var options: Config.options?.time ?? null
    readonly property alias clock: tick
    SystemClock {
        id: tick
        // seconds cost a wake-up each: only for those who show them
        precision: GlobalStates.screenLocked || options?.secondPrecision || options?.format.includes("ss") ? SystemClock.Seconds : SystemClock.Minutes
    }
    function say(format: string): string { return Qt.locale().toString(tick.date, format) }
    readonly property string time: say(options?.format ?? "hh:mm")
    readonly property string date: say(options?.dateFormat ?? "ddd, dd/MM")
    readonly property string shortDate: say(options?.shortDateFormat ?? "dd/MM")

    property string uptime: "0m"
    FileView { id: up; path: "/proc/uptime"; blockLoading: true }
    Timer {
        interval: 60000; repeat: true; running: true; triggeredOnStart: true
        onTriggered: {
            up.reload()
            const m = Math.floor(parseFloat(up.text()) / 60), parts = [[Math.floor(m / 1440), "d"], [Math.floor(m / 60) % 24, "h"], [m % 60, "m"]].filter(p => p[0] > 0)
            uptime = parts.map(p => p.join("")).join(", ") || "0m"
        }
    }
}
