pragma Singleton
import QtQuick
import Quickshell
import qs
import qs.services
import qs.modules.bars.ilya

// The numbers serpantinum's cards read, from Umbra's own sampler. It only runs while a card is on screen,
// and never once the lock is gone, even if a card had no time to say goodbye. The same for the bars that dance to the music.
Singleton {
    id: root
    property int cards: 0
    property int dancers: 0
    readonly property bool reading: cards > 0 && GlobalStates.screenLocked
    readonly property bool dancing: dancers > 0 && GlobalStates.screenLocked
    onReadingChanged: reading ? ResourceUsage.keepAlive() : ResourceUsage.releaseKeepAlive()
    onDancingChanged: dancing ? Cava.registerConsumer() : Cava.unregisterConsumer()
    Connections { target: GlobalStates; function onScreenLockedChanged() { if (!GlobalStates.screenLocked) { root.cards = 0; root.dancers = 0 } } }
    readonly property real cpu: ResourceUsage.cpuUsage * 100
    readonly property real temp: ResourceUsage.cpuTemp
    readonly property real ramPercent: ResourceUsage.memoryUsedPercentage * 100
    readonly property real ramGb: ResourceUsage.memoryUsedGb
    readonly property real diskPercent: ResourceUsage.diskUsedPercentage * 100
    readonly property real diskGb: ResourceUsage.diskUsedGb
    readonly property real diskTotalGb: ResourceUsage.diskTotalGb
    function subscribe(): void { cards++ }
    function unsubscribe(): void { cards = Math.max(0, cards - 1) }
    function dance(): void { dancers++ }
    function rest(): void { dancers = Math.max(0, dancers - 1) }
    function formatGb(gb: real): string {
        const units = "GTPEZY"
        let i = 0
        while (gb >= 1023.95 && i < units.length - 1) { gb /= 1024; i++ }
        return gb.toFixed(1) + units[i]
    }
}
