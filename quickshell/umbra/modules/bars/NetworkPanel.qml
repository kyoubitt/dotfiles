pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Networking

// Wi-Fi and Bluetooth: a switch, and the networks or devices as a plain list. A press connects; the one that is
// connected, or one that wants a password, opens a line below itself. NetworkManager through Quickshell's own module,
// iwd through NetLink.
Item {
    id: root
    readonly property real contentHeight: 14 + 38 + 12 + Math.max(120, Math.min(480, list.implicitHeight)) + 16
    property string tab: "wifi"
    property string open: ""                  // the row that is unfolded
    property string secret: ""
    property string failed: ""
    property string trying: ""
    function gotoTab(t: string): void { tab = t === "bt" ? "bt" : "wifi" }
    onTabChanged: { open = ""; secret = ""; failed = "" }

    // ---- Wi-Fi
    readonly property bool iwd: NetLink.iwd
    readonly property var wifi: (Networking.devices?.values ?? []).find(d => d.type === DeviceType.Wifi) ?? null
    readonly property var wired: (Networking.devices?.values ?? []).find(d => d.type === DeviceType.Wired && d.connected) ?? null
    readonly property bool wifiOn: iwd ? NetLink.wifiEnabled : Networking.wifiEnabled
    readonly property bool wiredOn: iwd ? NetLink.ethUp : !!wired
    function setWifi(on: bool): void { if (iwd) NetLink.setPowered(on); else Networking.wifiEnabled = on }
    readonly property var nets: {
        if (!wifiOn) return []
        const all = iwd ? NetLink.networks.map(n => ({ name: n.ssid, power: n.strength / 100, locked: n.secure, office: n.enterprise, known: !!NetLink.known[n.ssid], on: n.active, ref: null }))
            : (wifi?.networks?.values ?? []).filter(n => n.name).map(n => ({ name: n.name, power: n.signalStrength > 1 ? n.signalStrength / 100 : n.signalStrength, locked: n.security !== WifiSecurityType.Open && n.security !== WifiSecurityType.Owe,
                office: [WifiSecurityType.Wpa2Eap, WifiSecurityType.WpaEap, WifiSecurityType.Wpa3SuiteB192, WifiSecurityType.Leap, WifiSecurityType.DynamicWep].includes(n.security), known: n.known, on: n.connected, ref: n }))
        const best = {}
        for (const n of all) if (!best[n.name] || n.on || (!best[n.name].on && n.power > best[n.name].power)) best[n.name] = n
        // by thirds of strength, so the list does not shuffle with every small change
        return Object.values(best).sort((a, b) => b.on - a.on || b.known - a.known || Math.round(b.power * 3) - Math.round(a.power * 3) || a.name.localeCompare(b.name))
    }
    function bars(p: real): string { return p > 0.8 ? "signal_wifi_4_bar" : p > 0.55 ? "network_wifi_3_bar" : p > 0.3 ? "network_wifi_2_bar" : "network_wifi_1_bar" }
    function join(n: var, key: string): void {
        failed = ""; open = ""; trying = n.name; patience.restart()
        if (iwd) NetLink.connectTo(n.name, key); else if (key !== "") n.ref.connectWithPsk(key); else n.ref.connect()
        secret = ""
    }
    function press(n: var): void {
        if (n.on || (n.locked && !n.known)) { open = open === n.name ? "" : n.name; secret = ""; return }
        join(n, "")
    }
    function leave(n: var): void { if (iwd) NetLink.disconnectNow(); else n.ref.disconnect(); open = "" }
    function forget(n: var): void { if (iwd) NetLink.forget(n.name); else n.ref.forget(); open = "" }
    function sorry(name: string): void { if (trying !== name) return; trying = ""; failed = name; if (nets.find(n => n.name === name)?.locked) open = name }
    Timer { id: patience; interval: 25000; onTriggered: root.sorry(root.trying) }
    onNetsChanged: if (trying !== "" && nets.some(n => n.on && n.name === trying)) { trying = ""; patience.stop() }
    Instantiator {
        model: root.iwd ? null : root.wifi?.networks ?? null
        delegate: Connections { required property var modelData; target: modelData; ignoreUnknownSignals: true; function onConnectionFailed(): void { root.sorry(modelData.name) } }
    }
    // look for networks only while this is on screen
    readonly property bool looking: tab === "wifi" && wifiOn
    onLookingChanged: scan(looking)
    function scan(on: bool): void { if (iwd) { if (on) NetLink.scan() } else if (wifi) wifi.scannerEnabled = on }
    onWifiChanged: scan(looking)
    Component.onCompleted: scan(looking)
    Component.onDestruction: { if (!iwd && wifi) wifi.scannerEnabled = false; if (adapter?.discovering) adapter.discovering = false }

    // ---- Bluetooth
    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property bool btOn: adapter?.enabled ?? false
    readonly property bool searching: tab === "bt" && btOn
    onSearchingChanged: if (adapter && adapter.discovering !== searching) adapter.discovering = searching
    readonly property var gadgets: !btOn ? [] : [...(adapter?.devices.values ?? [])].filter(d => d.name && (d.paired || !/^([0-9A-F]{2}[-:]){5}/i.test(d.name))).sort((a, b) => b.connected - a.connected || b.paired - a.paired || a.name.localeCompare(b.name))
    function gadgetIcon(k: string): string {
        return /headset|headphone/.test(k) ? "headphones" : /audio|speaker/.test(k) ? "speaker" : /mouse/.test(k) ? "mouse" : /keyboard/.test(k) ? "keyboard" : /phone/.test(k) ? "smartphone" : /gaming|joystick/.test(k) ? "sports_esports" : /computer/.test(k) ? "computer" : /watch/.test(k) ? "watch" : "bluetooth"
    }

    Segments {
        id: tabs
        x: 18; y: 14; width: parent.width - 36 - 62
        items: [{ v: "wifi", t: "Wi-Fi", i: "wifi" }, { v: "bt", t: "Bluetooth", i: "bluetooth" }]
        value: root.tab; onPicked: v => root.tab = v
    }
    BarSwitch {
        anchors { right: parent.right; rightMargin: 20; verticalCenter: tabs.verticalCenter }
        visible: root.tab === "wifi" || !!root.adapter
        checked: root.tab === "wifi" ? root.wifiOn : root.btOn
        onToggled: if (root.tab === "wifi") root.setWifi(!root.wifiOn); else if (root.adapter) root.adapter.enabled = !root.adapter.enabled
    }

    component Small: BarButton {
        id: sm
        property string text
        property bool danger: false
        width: st.implicitWidth + 28; height: 34; radius: 17
        BarText { id: st; anchors.centerIn: parent; text: sm.text; color: sm.danger ? BarStyle.danger : sm.ink }
    }
    // a row and what unfolds below it
    component Entry: Column {
        id: entry
        property alias row: row
        property bool unfolded: false
        default property alias extra: fold.data
        width: parent.width
        PanelRow { id: row; width: parent.width }
        Item {
            width: parent.width; height: entry.unfolded ? 44 : 0; clip: true; visible: height > 0
            Behavior on height { NumberAnimation { duration: BarStyle.motionNormal; easing.type: Easing.OutCubic } }
            Row { id: fold; x: 44; y: 2; spacing: 8 }
        }
    }

    Flickable {
        x: 10; y: 14 + 38 + 12; width: parent.width - 20; height: parent.height - y - 14
        contentHeight: list.implicitHeight; clip: true; boundsBehavior: Flickable.StopAtBounds; interactive: contentHeight > height + 1
        Column {
            id: list
            width: parent.width; spacing: 2
            PanelRow { visible: root.tab === "wifi" && root.wiredOn; clickable: false; icon: "lan"; title: "Cable"; sub: "Connected"; on: true }
            Repeater {
                model: ScriptModel { values: root.tab === "wifi" ? root.nets : []; objectProp: "name" }
                delegate: Entry {
                    id: net
                    required property var modelData
                    row.icon: root.bars(modelData.power); row.title: modelData.name; row.on: modelData.on
                    row.sub: root.trying === modelData.name ? "Connecting…" : root.failed === modelData.name ? (modelData.locked ? "That didn't work. Check the password" : "That didn't work") : modelData.on ? "Connected" : modelData.office && !modelData.known ? "Needs a work or school login" : modelData.known ? "Saved" : ""
                    row.onTapped: if (!modelData.office || modelData.known || modelData.on) root.press(modelData)
                    row.onSecondary: if (modelData.known) root.open = root.open === modelData.name ? "" : modelData.name
                    unfolded: root.open === modelData.name
                    readonly property bool asks: !modelData.on && modelData.locked && (!modelData.known || root.failed === modelData.name)
                    row.trailing: BarIcon { visible: net.modelData.locked && !net.modelData.on; name: "lock"; size: 15; color: BarStyle.faint }
                    Small { visible: net.modelData.on; text: "Disconnect"; onTapped: root.leave(net.modelData) }
                    Small { visible: net.modelData.known && root.failed !== net.modelData.name; text: "Forget"; danger: true; onTapped: root.forget(net.modelData) }
                    Rectangle {
                        visible: net.asks
                        width: net.width - 44 - 12 - go.width - 8; height: 34; radius: 17; color: BarStyle.card
                        TextInput {
                            id: key
                            // only the field in sight takes keys: a password must never go to another network
                            readonly property bool live: net.unfolded && net.asks
                            enabled: live
                            onLiveChanged: { text = ""; if (live) forceActiveFocus(); else focus = false }
                            anchors { fill: parent; leftMargin: 14; rightMargin: 34 }
                            verticalAlignment: TextInput.AlignVCenter; clip: true; color: BarStyle.text; selectionColor: BarStyle.accent
                            font.family: probe.font.family; font.pixelSize: probe.font.pixelSize
                            echoMode: eye.shown ? TextInput.Normal : TextInput.Password
                            onTextChanged: root.secret = text
                            onAccepted: if (live && text.length >= 8) root.join(net.modelData, text)
                            BarText { id: probe; visible: key.text === ""; anchors.verticalCenter: parent.verticalCenter; text: "Password"; color: BarStyle.faint }
                        }
                        BarIcon { id: eye; property bool shown: false; anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter } name: shown ? "visibility_off" : "visibility"; size: 17; color: BarStyle.subtext; MouseArea { anchors { fill: parent; margins: -8 } cursorShape: Qt.PointingHandCursor; onClicked: eye.shown = !eye.shown } }
                    }
                    Small { id: go; visible: net.asks; tone: "filled"; opacity: root.secret.length >= 8 ? 1 : 0.5; text: "Connect"; onTapped: if (root.secret.length >= 8) root.join(net.modelData, root.secret) }
                }
            }
            Repeater {
                model: ScriptModel { values: root.tab === "bt" ? root.gadgets : [] }
                delegate: Entry {
                    id: gad
                    required property var modelData
                    readonly property bool busy: modelData.pairing || modelData.state === BluetoothDeviceState.Connecting || modelData.state === BluetoothDeviceState.Disconnecting
                    row.icon: root.gadgetIcon(String(modelData.icon ?? "")); row.title: modelData.name; row.on: modelData.connected
                    row.sub: busy ? (modelData.pairing ? "Pairing…" : "One moment…") : modelData.connected ? (modelData.batteryAvailable ? "Connected, " + Math.round(modelData.battery * 100) + "%" : "Connected") : modelData.paired ? "Saved" : ""
                    // a new one is trusted as soon as it is paired, then connected
                    property bool fresh: false
                    Connections { target: gad.modelData; function onPairedChanged(): void { if (gad.fresh && gad.modelData.paired) { gad.fresh = false; gad.modelData.trusted = true; gad.modelData.connect() } } }
                    row.onTapped: if (modelData.connected) root.open = root.open === modelData.address ? "" : modelData.address; else if (modelData.paired) modelData.connect(); else { fresh = true; modelData.pair() }
                    row.onSecondary: if (modelData.paired) root.open = root.open === modelData.address ? "" : modelData.address
                    unfolded: root.open === modelData.address && modelData.paired
                    Small { visible: gad.modelData.connected; text: "Disconnect"; onTapped: { gad.modelData.disconnect(); root.open = "" } }
                    Small { visible: gad.modelData.paired; text: "Forget"; danger: true; onTapped: { gad.modelData.forget(); root.open = "" } }
                }
            }
            BarText {
                visible: root.tab === "wifi" ? root.nets.length === 0 && !root.wiredOn : root.gadgets.length === 0
                x: 12; topPadding: 12; width: parent.width - 24; wrapMode: Text.Wrap; color: BarStyle.subtext
                text: root.tab === "wifi" ? (!root.iwd && !root.wifi ? "No Wi-Fi adapter found" : root.wifiOn ? "Looking for networks…" : "Wi-Fi is off") : !root.adapter ? "No Bluetooth adapter found" : root.btOn ? "Looking for devices. Put yours in pairing mode" : "Bluetooth is off"
            }
        }
    }
}
