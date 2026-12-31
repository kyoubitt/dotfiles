import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Bluetooth
import Quickshell.Services.UPower
import qs
import qs.services
import "ilya" as Ilya

// The switches of the left panel: Wi-Fi and Bluetooth with their name and a way into their panel, eight round ones below.
Column {
    id: root
    spacing: 14

    function details(kind: string): void { BarState.sidebar = ""; GlobalStates.barPopup = { kind: kind, tab: "", x: 0, side: "" } }

    Column {
        width: parent.width; spacing: 2
        WideToggle {
            icon: NetLink.iwd ? NetLink.icon : Network.materialSymbol; title: "Wi-Fi"
            on: NetLink.iwd ? NetLink.wifiEnabled : Network.wifiEnabled
            sub: !on ? "Off" : (NetLink.iwd ? NetLink.ssid : Network.networkName) || (Network.ethernet || NetLink.ethUp ? "Cable" : "Not connected")
            onTapped: if (NetLink.iwd) NetLink.setPowered(!NetLink.wifiEnabled); else Network.toggleWifi()
            onMore: root.details("wifi")
        }
        WideToggle {
            visible: BluetoothStatus.available
            icon: BluetoothStatus.connected ? "bluetooth_connected" : "bluetooth"; title: "Bluetooth"
            on: BluetoothStatus.enabled
            sub: !on ? "Off" : BluetoothStatus.activeDeviceSummary() || "On"
            onTapped: { const a = Bluetooth.defaultAdapter; if (a) a.enabled = !a.enabled }
            onMore: root.details("bt")
        }
    }
    Grid {
        columns: 4; rowSpacing: 8
        RoundToggle { icon: Notifications.silent ? "notifications_off" : "notifications"; title: Notifications.silent ? "Muted" : "Messages"; on: Notifications.silent; onTapped: Notifications.toggleSilent(); onMore: BarState.settingsPage("Alerts") }
        RoundToggle { icon: "bedtime"; title: "Night light"; on: BarTools.nightLight; onTapped: BarTools.toggleNightLight() }
        RoundToggle { icon: "coffee"; title: "Awake"; on: BarTools.caffeine; onTapped: BarTools.toggleCaffeine() }
        // steps through the three looks
        RoundToggle { readonly property var now: BarStyle.looks.find(k => k.v === BarStyle.glassStyle); icon: now.i; title: now.l; onTapped: BarStyle.nextLook(); onMore: { BarState.closeAll(); BarState.settingsPage("look") } }
        RoundToggle { icon: BarTools.recording ? "stop_circle" : "videocam"; title: BarTools.recording ? BarTools.clock(BarTools.recordSeconds) : "Record"; on: BarTools.recording
            onTapped: { if (BarTools.recordPhase !== "idle") BarTools.stopRecording(); else { BarState.closeAll(); away.go = () => Quickshell.execDetached(["qs", "ipc", "--pid", String(Quickshell.processId), "call", "screenshot", "video"]); away.restart() } }
            onMore: { BarState.closeAll(); BarState.settingsPage("Screen capture") } }
        RoundToggle { icon: "sports_esports"; title: "Game mode"; on: GameMode.active; onTapped: GameMode.toggle(); onMore: { BarState.closeAll(); BarState.settingsPage("Game mode") } }
        // power mode: saver, balanced and, where the laptop has it, fast
        RoundToggle {
            id: mode
            readonly property var ways: [{ p: PowerProfile.PowerSaver, v: "power-saver", t: "Saver", i: "eco" }, { p: PowerProfile.Balanced, v: "balanced", t: "Balanced", i: "balance" }].concat(PowerProfiles.hasPerformanceProfile ? [{ p: PowerProfile.Performance, v: "performance", t: "Fast", i: "speed" }] : [])
            readonly property int at: Math.max(0, ways.findIndex(w => w.p === PowerProfiles.profile))
            icon: ways[at].i; title: ways[at].t; on: ways[at].v !== "balanced"
            onTapped: { const to = ways[(at + 1) % ways.length]; PowerProfiles.profile = to.p; setter.command = ["powerprofilesctl", "set", to.v]; setter.running = true }
            onMore: root.details("battery")
            Process { id: setter }
        }
        RoundToggle { visible: Focus.offered; icon: "self_improvement"; title: Focus.on ? BarTools.clock(Focus.left) : "Focus"; on: Focus.on; onTapped: Focus.toggle(); onMore: { BarState.closeAll(); BarState.settingsPage("Extras") } }
    }
    // what needs the panel out of the picture first; it belongs to the shell, so it runs although the panel is closing
    Timer { id: away; property var go: null; interval: 320; onTriggered: { if (go) go(); go = null } }
}
