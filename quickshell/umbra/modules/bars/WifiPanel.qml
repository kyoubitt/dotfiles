pragma ComponentBehavior: Bound

import QtQuick
import QtQml
import Quickshell.Io
import Quickshell.Networking

// Wi-Fi, as bubbles (OrbitPanel). NetworkManager through Quickshell's own module, iwd through NetLink.
OrbitPanel {
    id: root
    property string failedAt: ""
    property string trying: ""

    readonly property bool iwd: NetLink.iwd
    readonly property var wifi: (Networking.devices?.values ?? []).find(d => d.type === DeviceType.Wifi) ?? null
    readonly property bool wired: iwd ? NetLink.ethUp : (Networking.devices?.values ?? []).some(d => d.type === DeviceType.Wired && d.connected)
    readonly property var nets: {
        if (!on) return []
        const all = iwd ? NetLink.networks.map(n => ({ name: n.ssid, power: n.strength / 100, locked: n.secure, office: n.enterprise, known: !!NetLink.known[n.ssid], on: n.active, ref: null }))
            : (wifi?.networks?.values ?? []).filter(n => n.name).map(n => ({ name: n.name, power: n.signalStrength > 1 ? n.signalStrength / 100 : n.signalStrength, locked: n.security !== WifiSecurityType.Open && n.security !== WifiSecurityType.Owe,
                office: [WifiSecurityType.Wpa2Eap, WifiSecurityType.WpaEap, WifiSecurityType.Wpa3SuiteB192, WifiSecurityType.Leap, WifiSecurityType.DynamicWep].includes(n.security), known: n.known, on: n.connected, ref: n }))
        const best = {}
        for (const n of all) if (!best[n.name] || n.on || (!best[n.name].on && n.power > best[n.name].power)) best[n.name] = n
        // by thirds of strength, so nothing changes places with every small change
        return Object.values(best).sort((a, b) => b.on - a.on || b.known - a.known || Math.round(b.power * 3) - Math.round(a.power * 3) || a.name.localeCompare(b.name))
    }
    readonly property var current: nets.find(n => n.on) ?? null
    function bars(p: real): string { return p > 0.8 ? "signal_wifi_4_bar" : p > 0.55 ? "network_wifi_3_bar" : p > 0.3 ? "network_wifi_2_bar" : "network_wifi_1_bar" }
    function strength(p: real): string { return p > 0.75 ? "strong" : p > 0.45 ? "good" : "weak" }

    title: "Wi-Fi"
    present: iwd || !!wifi
    on: iwd ? NetLink.wifiEnabled : Networking.wifiEnabled
    icon: "wifi"; iconOff: "wifi_off"
    empty: wired ? "On cable" : "Looking"
    busy: trying
    joined: current ? { name: current.name, icon: bars(current.power), note: (band !== "" ? band + ", " : "") + strength(current.power) } : null
    pills: nets.filter(n => !n.on).map(n => ({ key: n.name, name: n.name, icon: bars(n.power), known: n.known, busy: trying === n.name, failed: failedAt === n.name,
        note: trying === n.name ? "Connecting" : failedAt === n.name ? "That didn't work" : n.known ? "Saved" : n.office ? "Work sign-in" : n.locked ? "Password" : "Open" }))

    // which band it is on: the kernel gives a frequency
    property string band: ""
    onCurrentChanged: ask.restart()
    Timer { id: ask; interval: 60; onTriggered: { if (!root.current) root.band = ""; else if (!look.running) look.running = true } }
    Process {
        id: look
        command: ["sh", "-c", "for d in /sys/class/net/*/wireless; do iw dev \"$(basename \"${d%/wireless}\")\" link; done 2>/dev/null"]
        stdout: StdioCollector { onStreamFinished: { const f = Number(text.match(/freq:\s*([\d.]+)/)?.[1] ?? 0); root.band = f > 5900 ? "6 GHz" : f > 4900 ? "5 GHz" : f > 2000 ? "2.4 GHz" : "" } }
    }

    onPower: { asking = ""; picked = ""; if (iwd) NetLink.setPowered(!on); else Networking.wifiEnabled = !on }
    onPress: key => {
        const n = nets.find(k => k.name === key)
        if (!n || trying !== "" || (n.office && !n.known)) return
        askNote = ""
        if (n.locked && (!n.known || failedAt === key)) { asking = asking === key ? "" : key; return }
        asking = ""; join(n, "")
    }
    onSecret: (key, text) => { const n = nets.find(k => k.name === key); asking = ""; if (n) join(n, text) }
    onCancel: { asking = ""; askNote = "" }
    onLeave: { if (iwd) NetLink.disconnectNow(); else current?.ref.disconnect() }
    onForget: key => { failedAt = ""; if (iwd) NetLink.forget(key); else nets.find(k => k.name === key)?.ref.forget() }
    function join(n: var, key: string): void {
        failedAt = ""; trying = n.name; patience.restart()
        if (iwd) NetLink.connectTo(n.name, key); else if (key !== "") n.ref.connectWithPsk(key); else n.ref.connect()
    }
    function sorry(name: string): void {
        if (name === "" || trying !== name) return
        trying = ""; patience.stop(); failedAt = name
        if (asking === "" && nets.find(n => n.name === name)?.locked) { askNote = "Check the password"; asking = name }
    }
    Timer { id: patience; interval: 25000; onTriggered: root.sorry(root.trying) }
    onNetsChanged: {
        if (trying !== "" && nets.some(n => n.on && n.name === trying)) { trying = ""; patience.stop() }
        // the network that is being asked about went out of reach
        if (asking !== "" && !nets.some(n => n.name === asking)) asking = ""
    }
    Instantiator {
        model: root.iwd ? null : root.wifi?.networks ?? null
        delegate: Connections { required property var modelData; target: modelData; ignoreUnknownSignals: true; function onConnectionFailed(): void { root.sorry(modelData.name) } }
    }
    // look for networks only while this is on screen
    function scan(yes: bool): void { if (iwd) { if (yes) NetLink.scan() } else if (wifi) wifi.scannerEnabled = yes }
    onOnChanged: scan(on)
    onWifiChanged: scan(on)
    Component.onCompleted: { scan(on); ask.restart() }
    Component.onDestruction: if (!iwd && wifi) wifi.scannerEnabled = false
}
