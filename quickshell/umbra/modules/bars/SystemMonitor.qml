import QtQuick
import Quickshell
import Quickshell.Io
import qs.services

// What the computer is busy with: four loads, the network, and the apps that use the most right now. It only looks
// while it is open.
Item {
    id: root
    readonly property real contentHeight: body.contentWantedHeight
    Component.onCompleted: ResourceUsage.keepAlive()
    Component.onDestruction: ResourceUsage.releaseKeepAlive()

    property real memUsed: 0         // GB
    property real memTotal: 0
    property real rx: 0              // bytes per second
    property real tx: 0
    property real uptime: 0
    property var busy: []            // [{ name, load }], load as a share of the whole processor
    property var was: ({ t: 0, rx: 0, tx: 0, cpu: 0, procs: {} })
    function speed(b: real): string { return b >= 1048576 ? (b / 1048576).toFixed(1) + " MB/s" : b >= 1024 ? Math.round(b / 1024) + " KB/s" : Math.round(b) + " B/s" }
    function span(s: real): string { const d = Math.floor(s / 86400), h = Math.floor(s % 86400 / 3600), m = Math.floor(s % 3600 / 60); return d > 0 ? d + " d " + h + " h" : h > 0 ? h + " h " + m + " min" : m + " min" }

    function parse(out: string): void {
        const p = out.split("---\n"), mem = {}
        for (const l of (p[0] ?? "").split("\n")) { const m = l.match(/^(\w+):\s+(\d+)/); if (m) mem[m[1]] = Number(m[2]) / 1048576 }
        memTotal = mem.MemTotal ?? 0; memUsed = memTotal - (mem.MemAvailable ?? 0)
        const net = (p[1] ?? "").trim().split(/\s+/).map(Number), t = Date.now(), cpu = Number((p[2] ?? "0").trim()), procs = {}
        uptime = Number((p[3] ?? "0").trim()) || 0
        for (const l of (p[4] ?? "").split("\n")) { const i = l.indexOf(" "); if (i > 0) { const n = l.slice(i + 1); procs[n] = (procs[n] ?? 0) + Number(l.slice(0, i)) } }
        if (was.t > 0) {
            const dt = (t - was.t) / 1000, dc = Math.max(1, cpu - was.cpu)
            rx = Math.max(0, (net[0] - was.rx) / dt); tx = Math.max(0, (net[1] - was.tx) / dt)
            busy = Object.keys(procs).map(n => ({ name: n, load: Math.max(0, procs[n] - (was.procs[n] ?? procs[n])) / dc })).filter(k => k.load >= 0.005).sort((a, b) => b.load - a.load).slice(0, 5)
        }
        was = { t: t, rx: net[0] || 0, tx: net[1] || 0, cpu: cpu, procs: procs }
    }
    Process {
        id: look
        command: ["sh", "-c", "grep -E '^Mem(Total|Available):' /proc/meminfo; echo ---; awk 'NR>2 && $1 !~ /^lo:/ {r+=$2; t+=$10} END {print r+0, t+0}' /proc/net/dev; echo ---; awk '/^cpu /{s=0; for(i=2;i<=9;i++) s+=$i; print s}' /proc/stat; echo ---; cut -d' ' -f1 /proc/uptime; echo ---; cat /proc/[0-9]*/stat 2>/dev/null | awk '{a=index($0,\"(\"); b=match($0,/\\) [A-Z] /); n=substr($0,a+1,b-a-1); split(substr($0,b+2),f,\" \"); print f[12]+f[13], n}'"]
        stdout: StdioCollector { onStreamFinished: root.parse(text) }
    }
    Timer { interval: root.was.t > 0 ? 2000 : 700; repeat: true; running: true; triggeredOnStart: true; onTriggered: if (!look.running) look.running = true }

    component Load: Column {
        id: ld
        property string icon
        property string name
        property string note
        property string figure: Math.round(load * 100) + "%"
        property real load: 0
        readonly property bool hot: load >= 0.9
        width: Math.floor(parent.width / 2); spacing: 2
        Dial {
            anchors.horizontalCenter: parent.horizontalCenter; width: 116; fixed: true; value: ld.load; tone: ld.hot ? BarStyle.danger : BarStyle.accent
            BarText { anchors.centerIn: parent; text: ld.figure; font.pixelSize: BarStyle.px(23); font.weight: Font.Bold; font.features: { "tnum": 1 } }
            BarIcon { anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 6 } name: ld.icon; size: 20; color: ld.hot ? BarStyle.danger : BarStyle.subtext }
        }
        BarText { anchors.horizontalCenter: parent.horizontalCenter; text: ld.name; font.weight: Font.DemiBold }
        BarText { anchors.horizontalCenter: parent.horizontalCenter; text: ld.note !== "" ? ld.note : " "; color: BarStyle.subtext; font.pixelSize: BarStyle.px(12) }
    }
    component Fact: Row {
        property string icon
        property string text
        spacing: 6
        BarIcon { anchors.verticalCenter: parent.verticalCenter; name: parent.icon; size: 17; color: BarStyle.subtext }
        BarText { anchors.verticalCenter: parent.verticalCenter; text: parent.text; font.features: { "tnum": 1 } }
    }

    PanelBody {
        id: body
        PanelTitle { title: "System"; sub: "Up " + root.span(root.uptime) }
        Grid {
            width: parent.width; columns: 2; rowSpacing: 10
            Load { icon: "memory"; name: "Processor"; load: ResourceUsage.cpuUsage }
            Load { icon: "developer_board"; name: "Memory"; note: root.memUsed.toFixed(1) + " of " + root.memTotal.toFixed(0) + " GB"; load: root.memTotal > 0 ? root.memUsed / root.memTotal : 0 }
            Load { visible: ResourceUsage.gpuAvailable; icon: "videogame_asset"; name: "Graphics"; load: ResourceUsage.gpuUsage }
            // a full ring is 100 degrees
            Load { visible: ResourceUsage.cpuTemp > 0; icon: "device_thermostat"; name: "Temperature"; load: ResourceUsage.cpuTemp / 100; figure: Math.round(ResourceUsage.cpuTemp) + "°" }
        }
        Row {
            x: 4; spacing: 20
            Fact { icon: "arrow_downward"; text: root.speed(root.rx) }
            Fact { icon: "arrow_upward"; text: root.speed(root.tx) }
            Fact { icon: "hard_drive"; text: Math.round(ResourceUsage.diskUsedPercentage * 100) + "% full" }
        }
        Column {
            width: parent.width; spacing: 2; visible: root.busy.length > 0
            PanelLabel { text: "Busiest right now"; bottomPadding: 2 }
            Repeater {
                model: root.busy
                delegate: Item {
                    required property var modelData
                    width: parent.width; height: 26
                    BarText { x: 4; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 70; elide: Text.ElideRight; text: modelData.name }
                    BarText { anchors { right: parent.right; rightMargin: 4; verticalCenter: parent.verticalCenter } text: (modelData.load * 100).toFixed(modelData.load < 0.1 ? 1 : 0) + "%"; color: BarStyle.subtext; font.features: { "tnum": 1 } }
                }
            }
        }
    }
}
