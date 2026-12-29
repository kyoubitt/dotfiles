import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Bluetooth
import Quickshell.Services.UPower
import qs
import qs.services

// The switches of the left panel: Wi-Fi and Bluetooth with their name and a way into their panel, eight round ones below.
Column {
    id: root
    spacing: 14

    function details(kind: string): void { BarState.sidebar = ""; GlobalStates.barPopup = { kind: kind, tab: "", x: 0, side: "" } }

    // tap: on or off; the arrow: its panel
    component Wide: Rectangle {
        id: wide
        property string icon
        property string title
        property string sub
        property bool on: false
        signal tapped()
        signal more()
        width: root.width; height: 56; radius: BarStyle.radiusMedium
        color: "transparent"
        BarHoverFill { anchors.fill: parent; radius: parent.radius; hovered: wh.hovered; pressed: wm.pressed }
        HoverHandler { id: wh; cursorShape: Qt.PointingHandCursor }
        MouseArea { id: wm; anchors.fill: parent; acceptedButtons: Qt.LeftButton | Qt.RightButton; onClicked: m => { if (m.button === Qt.RightButton) wide.more(); else wide.tapped() } }
        SoftLight { x: -12; y: -12; width: 80; height: 80; on: wide.on }
        Rectangle {
            x: 6; anchors.verticalCenter: parent.verticalCenter; width: 44; height: 44; radius: 22
            color: wide.on ? BarStyle.accent : BarStyle.card
            Behavior on color { ColorAnimation { duration: BarStyle.motionFast } }
            BarIcon { anchors.centerIn: parent; name: wide.icon; size: 23; fill: 1; color: wide.on ? BarStyle.onAccent : BarStyle.subtext }
        }
        Column {
            x: 62; anchors.verticalCenter: parent.verticalCenter; width: parent.width - x - 48
            BarText { width: parent.width; elide: Text.ElideRight; text: wide.title; font.pixelSize: BarStyle.px(16); font.weight: Font.Bold }
            BarText { width: parent.width; elide: Text.ElideRight; text: wide.sub; font.pixelSize: BarStyle.px(13); color: BarStyle.subtext }
        }
        PanelButton { anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter } tone: "plain"; radius: 18; icon: "chevron_right"; tip: "More"; onTapped: wide.more() }
    }
    component Round: Item {
        id: rd
        property string icon
        property string title
        property bool on: false
        signal tapped()
        signal more()
        width: Math.floor(root.width / 4); height: 80
        SoftLight { anchors.horizontalCenter: parent.horizontalCenter; y: -18; width: 92; height: 92; on: rd.on }
        BarButton {
            anchors.horizontalCenter: parent.horizontalCenter
            width: 56; height: 56; radius: 28; tone: "plain"; toggled: rd.on
            onTapped: rd.tapped(); onSecondary: rd.more()
            BarIcon { anchors.centerIn: parent; name: rd.icon; size: 26; fill: rd.on ? 1 : 0; color: parent.parent.ink }
        }
        BarText { anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom } text: rd.title; font.pixelSize: BarStyle.px(12); font.weight: rd.on ? Font.DemiBold : Font.Medium; color: rd.on ? BarStyle.text : BarStyle.subtext }
    }

    Column {
        width: parent.width; spacing: 2
        Wide {
            icon: NetLink.iwd ? NetLink.icon : Network.materialSymbol; title: "Wi-Fi"
            on: NetLink.iwd ? NetLink.wifiEnabled : Network.wifiEnabled
            sub: !on ? "Off" : (NetLink.iwd ? NetLink.ssid : Network.networkName) || (Network.ethernet || NetLink.ethUp ? "Cable" : "Not connected")
            onTapped: if (NetLink.iwd) NetLink.setPowered(!NetLink.wifiEnabled); else Network.toggleWifi()
            onMore: root.details("wifi")
        }
        Wide {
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
        Round { icon: Notifications.silent ? "notifications_off" : "notifications"; title: Notifications.silent ? "Muted" : "Messages"; on: Notifications.silent; onTapped: Notifications.toggleSilent(); onMore: BarState.settingsPage("Alerts") }
        Round { icon: "bedtime"; title: "Night light"; on: BarTools.nightLight; onTapped: BarTools.toggleNightLight() }
        Round { icon: "coffee"; title: "Stay awake"; on: BarTools.caffeine; onTapped: BarTools.toggleCaffeine() }
        // steps through the three looks
        Round { readonly property var now: BarStyle.looks.find(k => k.v === BarStyle.glassStyle); icon: now.i; title: now.l; onTapped: BarStyle.nextLook(); onMore: { BarState.closeAll(); BarState.settingsPage("look") } }
        Round { icon: BarTools.recording ? "stop_circle" : "videocam"; title: BarTools.recording ? BarTools.clock(BarTools.recordSeconds) : "Record"; on: BarTools.recording
            onTapped: { if (BarTools.recordPhase !== "idle") BarTools.stopRecording(); else { BarState.closeAll(); away.go = () => Quickshell.execDetached(["qs", "ipc", "--pid", String(Quickshell.processId), "call", "screenshot", "video"]); away.restart() } }
            onMore: { BarState.closeAll(); BarState.settingsPage("Screen capture") } }
        Round { icon: "sports_esports"; title: "Game mode"; on: GameMode.active; onTapped: GameMode.toggle(); onMore: { BarState.closeAll(); BarState.settingsPage("Game mode") } }
        // power mode: saver, balanced and, where the laptop has it, fast
        Round {
            id: mode
            readonly property var ways: [{ p: PowerProfile.PowerSaver, v: "power-saver", t: "Saver", i: "eco" }, { p: PowerProfile.Balanced, v: "balanced", t: "Balanced", i: "balance" }].concat(PowerProfiles.hasPerformanceProfile ? [{ p: PowerProfile.Performance, v: "performance", t: "Fast", i: "speed" }] : [])
            readonly property int at: Math.max(0, ways.findIndex(w => w.p === PowerProfiles.profile))
            icon: ways[at].i; title: ways[at].t; on: ways[at].v !== "balanced"
            onTapped: { const to = ways[(at + 1) % ways.length]; PowerProfiles.profile = to.p; setter.command = ["powerprofilesctl", "set", to.v]; setter.running = true }
            onMore: root.details("battery")
            Process { id: setter }
        }
        Round { visible: Focus.offered; icon: "self_improvement"; title: Focus.on ? BarTools.clock(Focus.left) : "Focus"; on: Focus.on; onTapped: Focus.toggle(); onMore: { BarState.closeAll(); BarState.settingsPage("Extras") } }
    }
    // what needs the panel out of the picture first; it belongs to the shell, so it runs although the panel is closing
    Timer { id: away; property var go: null; interval: 320; onTriggered: { if (go) go(); go = null } }
}
