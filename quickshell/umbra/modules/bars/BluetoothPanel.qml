pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Bluetooth

// Bluetooth, as bubbles (OrbitPanel). The bubble is the device in use; a second connected one stays on its pill.
OrbitPanel {
    id: root
    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property var gadgets: !on ? [] : [...(adapter?.devices.values ?? [])].filter(d => d.name && (d.paired || !/^([0-9A-F]{2}[-:]){5}/i.test(d.name))).sort((a, b) => b.connected - a.connected || b.paired - a.paired || a.name.localeCompare(b.name))
    readonly property var current: gadgets.find(d => d.connected) ?? null
    function working(d: var): bool { return d.pairing || d.state === BluetoothDeviceState.Connecting || d.state === BluetoothDeviceState.Disconnecting }
    function gadgetIcon(k: string): string {
        return /headset|headphone/.test(k) ? "headphones" : /audio|speaker/.test(k) ? "speaker" : /mouse/.test(k) ? "mouse" : /keyboard/.test(k) ? "keyboard" : /phone/.test(k) ? "smartphone" : /gaming|joystick/.test(k) ? "sports_esports" : /computer/.test(k) ? "computer" : /tv|video|display/.test(k) ? "tv" : "bluetooth"
    }
    function charge(d: var): string { return d.batteryAvailable ? Math.round(d.battery * 100) + "%" : "" }

    title: "Bluetooth"
    present: !!adapter
    on: adapter?.enabled ?? false
    icon: "bluetooth"; iconOff: "bluetooth_disabled"
    empty: "Looking"
    joined: current ? { name: current.name, icon: gadgetIcon(String(current.icon ?? "")), note: charge(current) !== "" ? "Battery " + charge(current) : "Connected" } : null
    pills: gadgets.filter(d => d !== current).map(d => ({ key: d.address, name: d.name, icon: gadgetIcon(String(d.icon ?? "")), known: d.paired, busy: working(d), failed: false,
        note: d.pairing ? "Pairing" : working(d) ? "One moment" : d.connected ? "Connected" + (charge(d) !== "" ? ", " + charge(d) : "") : d.paired ? "Saved" : "New" }))

    property string fresh: ""              // being paired: trusted and connected as soon as that is done
    readonly property var freshOne: gadgets.find(d => d.address === fresh) ?? null
    readonly property bool freshPaired: freshOne?.paired ?? false
    onFreshPairedChanged: if (freshPaired) Qt.callLater(root.welcome)
    function welcome(): void { const d = freshOne; fresh = ""; if (d) { d.trusted = true; d.connect() } }

    onPower: { picked = ""; if (adapter) adapter.enabled = !adapter.enabled }
    onPress: key => {
        const d = gadgets.find(k => k.address === key)
        if (!d || working(d)) return
        if (d.connected) d.disconnect(); else if (d.paired) d.connect(); else { fresh = key; d.pair() }
    }
    onLeave: current?.disconnect()
    onForget: key => gadgets.find(k => k.address === key)?.forget()

    readonly property bool searching: on
    onSearchingChanged: search(searching)
    function search(yes: bool): void { if (adapter && adapter.enabled && adapter.discovering !== yes) adapter.discovering = yes }
    Component.onCompleted: search(on)
    Component.onDestruction: if (adapter?.discovering) adapter.discovering = false
}
