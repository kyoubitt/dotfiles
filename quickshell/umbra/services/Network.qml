pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// The little there is to know for the bar: is there a cable, is the radio on, how good is the signal. rfkill knows about the
// radio whichever program runs the wifi; the rest is there when NetworkManager is. The panel's own list comes from NetLink.
Singleton {
    id: root

    property bool wifiEnabled: false
    property bool ethernet: false
    property string networkName: ""
    property string wifiState: ""           // connected, connecting, unavailable...
    property int strength: 0
    readonly property string materialSymbol: ethernet ? "lan"
        : wifiEnabled ? ["signal_wifi_0_bar", "network_wifi_1_bar", "network_wifi_2_bar", "network_wifi_3_bar", "network_wifi", "signal_wifi_4_bar"][Math.max(0, Math.min(5, Math.ceil(strength / 16.7) - 1))]
        : wifiState.startsWith("connecting") ? "signal_wifi_statusbar_not_connected" : wifiState === "unavailable" ? "signal_wifi_off" : wifiState === "" || wifiState === "disconnected" ? "wifi_find" : "signal_wifi_bad"

    function toggleWifi(): void { wifiEnabled = !wifiEnabled; Quickshell.execDetached(["rfkill", "toggle", "wifi"]); poll.restart() }     // shown at once, checked at the next look

    Timer { id: poll; interval: 4000; repeat: true; running: true; onTriggered: radio.running = true }
    Process {
        id: radio
        running: true
        command: ["rfkill", "--json", "list", "wifi"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { const it = JSON.parse(text).rfkilldevices?.[0]; root.wifiEnabled = it?.soft === "unblocked" && it.hard === "unblocked" } catch (e) {}
            }
        }
    }

    // NetworkManager says when something changes; what it is, is asked afterwards
    Process {
        id: watch
        running: true
        command: ["nmcli", "monitor"]
        environment: ({ LC_ALL: "C" })
        stdout: SplitParser { onRead: ask.restart() }
        onExited: retry.start()
    }
    Timer { id: retry; interval: 10000; onTriggered: watch.running = true }
    Timer { id: ask; interval: 150; running: true; onTriggered: state.running = true }
    Process {
        id: state
        command: ["sh", "-c", "nmcli -t -f TYPE,STATE,CONNECTION device; echo; nmcli -t -f IN-USE,SIGNAL device wifi list --rescan no"]
        environment: ({ LC_ALL: "C" })
        stdout: StdioCollector {
            onStreamFinished: {
                const [devices, nets] = (text + "\n\n").split("\n\n").map(part => part.split("\n").map(l => l.split(":")))
                const wifi = devices.find(d => d[0] === "wifi"), cable = devices.find(d => d[0] === "ethernet" && d[1].startsWith("connected"))
                root.ethernet = !!cable
                root.wifiState = wifi?.[1] ?? ""
                root.networkName = (cable ?? (wifi?.[1].startsWith("connected") ? wifi : null))?.slice(2).join(":").replace(/\\:/g, ":") ?? ""
                root.strength = parseInt(nets.find(n => n[0] === "*")?.[1] ?? "0")
            }
        }
    }
}
