pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common

// Warm light in the evening, by wlsunset. On its own it goes by the sun where the computer is, or by the hours in the
// settings while that place is not known. Switched by hand it stays that way until the next of those hours has passed.
Singleton {
    id: root

    property bool active: false
    readonly property var options: Config.options?.light?.night ?? null
    readonly property int warmth: options?.colorTemperature ?? 5000
    readonly property bool automatic: options?.automatic ?? false
    property var byHand: null               // { on, since }
    property var place: null                // { lat, lon }
    property string mode: ""               // what runs: off, sun or night (all day long); empty until that is known
    readonly property bool known: mode !== ""

    function minutes(clock: string): int { const [h, m] = clock.split(":").map(Number); return h * 60 + (m || 0) }
    readonly property int from: minutes(options?.from ?? "19:00")
    readonly property int to: minutes(options?.to ?? "06:30")
    readonly property int now: DateTime.clock.hours * 60 + DateTime.clock.minutes
    readonly property bool dark: from < to ? now >= from && now < to : now >= from || now < to
    // the hours that have passed since then, over midnight too
    function passed(time: int, since: int): bool { return (time - since + 1440) % 1440 <= (now - since + 1440) % 1440 && time !== since }

    onNowChanged: if (byHand && automatic && (passed(from, byHand.since) || passed(to, byHand.since))) byHand = null
    onByHandChanged: decide()
    onDarkChanged: decide()
    onPlaceChanged: decide()
    onModeChanged: active = mode !== "off"
    onAutomaticChanged: if (byHand) byHand = null; else decide()
    onWarmthChanged: if (active) soon.restart()
    Timer { id: soon; interval: 300; onTriggered: root.run(root.mode) }

    function decide(): void {
        if (!known) return
        // one from before the shell started is left alone until the place is known
        if (!byHand && automatic && !place && mode === "sun") return
        const want = !(byHand ? byHand.on : automatic && (place !== null || dark)) ? "off" : byHand || !place ? "night" : "sun"
        if (want !== mode) run(want)
    }
    function toggle(): void { byHand = { on: !active, since: now } }
    function run(what: string): void {
        mode = what
        const light = ["wlsunset", "-T", "6500", "-t", String(warmth), ...(what === "night" ? ["-s", "00:00", "-S", "23:59"] : ["-l", String(place.lat), "-L", String(place.lon)])]
        // the old one has to be gone first: there can be only one
        change.next = ["sh", "-c", 'pkill -x wlsunset; for i in $(seq 40); do pidof -q wlsunset || break; sleep 0.05; done; [ $# = 0 ] || exec setsid -f "$@" > /dev/null 2>&1', "sh", ...(what === "off" ? [] : light)]
        if (!change.running) change.go()
    }
    Process {
        id: change
        property var next: null
        function go(): void { if (!next) return; command = next; next = null; running = true }
        onExited: Qt.callLater(go)
    }
    Process { running: Config.ready; command: ["pidof", "-q", "wlsunset"]; onExited: code => { root.mode = code !== 0 ? "off" : root.automatic ? "sun" : "night"; root.decide() } }

    // where the computer is, by its address on the net
    Process {
        id: locate
        property var sources: ["http://ip-api.com/json/?fields=lat,lon", "https://ipwho.is/"]
        running: root.automatic && root.place === null
        command: ["curl", "-s", "--max-time", "10", sources[0]]
        stdout: StdioCollector { id: answer }
        onExited: {
            let d = {}
            try { d = JSON.parse(answer.text) } catch (e) {}
            const lat = d.lat ?? d.latitude, lon = d.lon ?? d.longitude
            if (typeof lat === "number" && typeof lon === "number") root.place = { lat, lon }
            else if (sources.length > 1) Qt.callLater(() => { sources = sources.slice(1); running = true })
        }
    }
}
