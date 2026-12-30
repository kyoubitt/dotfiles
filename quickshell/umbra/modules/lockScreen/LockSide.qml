import QtQuick
import qs.services
import qs.modules.common

// The computer, small in the corner of the lock screen: processor, memory, heat and disk.
Row {
    id: root
    property bool awake: false
    property real k: 1
    readonly property bool machine: Config.options?.bars?.lock?.system ?? true
    spacing: 22 * k; visible: machine && opacity > 0

    // read only while they can be seen
    readonly property bool watching: machine && awake
    onWatchingChanged: if (watching) ResourceUsage.keepAlive(); else ResourceUsage.releaseKeepAlive()
    Component.onDestruction: if (watching) ResourceUsage.releaseKeepAlive()

    LockFact { k: root.k; size: 16; icon: "memory"; text: Math.round(ResourceUsage.cpuUsage * 100) + "%"; alarm: ResourceUsage.cpuUsage > 0.9 }
    LockFact { k: root.k; size: 16; icon: "memory_alt"; text: Math.round(ResourceUsage.memoryUsedPercentage * 100) + "%"; alarm: ResourceUsage.memoryUsedPercentage > 0.9 }
    LockFact { k: root.k; size: 16; icon: "thermostat"; text: Math.round(ResourceUsage.cpuTemp) + "°"; alarm: ResourceUsage.cpuTemp > 90 }
    LockFact { k: root.k; size: 16; icon: "hard_drive"; text: Math.round(ResourceUsage.diskUsedPercentage * 100) + "%"; alarm: ResourceUsage.diskUsedPercentage > 0.95 }
}
