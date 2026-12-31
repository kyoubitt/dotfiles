pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common

// The time in up to four other places. `date` knows the time zones and their summer time; it is asked every five minutes.
Singleton {
    id: root

    readonly property var options: Config.options?.desktopWidgets?.worldClock ?? null
    readonly property var zones: { const own = [...(options?.timezones ?? [])].slice(0, 4); return own.length > 0 ? own : ["Asia/Tokyo", "Europe/London", "America/New_York"] }
    property var ahead: []                  // minutes ahead of the clock here
    onZonesChanged: ask.running = true

    function cityDisplayDate(i: int): date { return new Date(DateTime.clock.date.getTime() + (ahead[i] ?? 0) * 60000) }
    readonly property var entries: zones.map((zone, i) => { const h = cityDisplayDate(i).getHours(); return { zone, name: zone.split("/").pop().replace(/_/g, " "), isDay: h >= 6 && h < 18 } })

    Timer { interval: 300000; repeat: true; triggeredOnStart: true; running: root.options?.enable ?? false; onTriggered: ask.running = true }
    Process {
        id: ask
        command: ["sh", "-c", 'date +%z; for z; do TZ="$z" date +%z; done', "sh", ...root.zones]
        stdout: StdioCollector {
            onStreamFinished: {
                const [here, ...there] = text.trim().split("\n").map(z => (z[0] === "-" ? -1 : 1) * (60 * z.slice(1, 3) + +z.slice(3)))
                root.ahead = there.map(m => m - here)
            }
        }
    }
}
