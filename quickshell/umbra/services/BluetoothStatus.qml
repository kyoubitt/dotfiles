pragma Singleton

import Quickshell
import Quickshell.Bluetooth

// Bluetooth in a word: is there any, is it on, and what is connected.
Singleton {
    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property var linked: [...Bluetooth.devices.values].filter(d => d.connected)
    readonly property bool available: adapter !== null
    readonly property bool enabled: adapter?.enabled ?? false
    readonly property bool connected: linked.length > 0
    readonly property int count: enabled ? linked.length : 0
    readonly property string summary: count > 1 ? count + " devices" : count === 1 ? linked[0].name : ""
}
