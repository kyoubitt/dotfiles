import QtQuick
import Quickshell.Bluetooth
import qs
import qs.services

// The switches of the left panel: Wi-Fi and Bluetooth with their name and a way into their panel, three round ones below.
Column {
    id: root
    spacing: 14

    function details(tab: string): void { BarState.sidebar = ""; GlobalStates.barPopup = { kind: "network", tab: tab, x: 0, side: "" } }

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
        color: BarStyle.card
        BarHoverFill { anchors.fill: parent; radius: parent.radius; hovered: wh.hovered; pressed: wm.pressed }
        HoverHandler { id: wh; cursorShape: Qt.PointingHandCursor }
        MouseArea { id: wm; anchors.fill: parent; acceptedButtons: Qt.LeftButton | Qt.RightButton; onClicked: m => { if (m.button === Qt.RightButton) wide.more(); else wide.tapped() } }
        Rectangle {
            x: 9; anchors.verticalCenter: parent.verticalCenter; width: 38; height: 38; radius: 19
            color: wide.on ? BarStyle.accent : BarStyle.cardHigh
            Behavior on color { ColorAnimation { duration: BarStyle.motionFast } }
            BarIcon { anchors.centerIn: parent; name: wide.icon; size: 20; fill: 1; color: wide.on ? BarStyle.onAccent : BarStyle.subtext }
        }
        Column {
            x: 58; anchors.verticalCenter: parent.verticalCenter; width: parent.width - x - 48
            BarText { width: parent.width; elide: Text.ElideRight; text: wide.title; font.weight: Font.DemiBold }
            BarText { width: parent.width; elide: Text.ElideRight; text: wide.sub; font.pixelSize: BarStyle.px(12); color: BarStyle.subtext }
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
        width: Math.floor(root.width / 3); height: 78
        BarButton {
            anchors.horizontalCenter: parent.horizontalCenter
            width: 52; height: 52; radius: 26; toggled: rd.on
            onTapped: rd.tapped(); onSecondary: rd.more()
            BarIcon { anchors.centerIn: parent; name: rd.icon; size: 22; fill: rd.on ? 1 : 0; color: parent.parent.ink }
        }
        BarText { anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom } text: rd.title; font.pixelSize: BarStyle.px(12); color: BarStyle.subtext }
    }

    Column {
        width: parent.width; spacing: 8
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
    Row {
        Round { icon: Notifications.silent ? "notifications_off" : "notifications"; title: Notifications.silent ? "Muted" : "Messages"; on: Notifications.silent; onTapped: Notifications.toggleSilent(); onMore: BarState.settingsPage("Alerts") }
        Round { icon: "bedtime"; title: "Night light"; on: BarTools.nightLight; onTapped: BarTools.toggleNightLight() }
        // steps through the three looks
        Round { readonly property var now: BarStyle.looks.find(k => k.v === BarStyle.glassStyle); icon: now.i; title: now.l; onTapped: BarStyle.nextLook(); onMore: { BarState.closeAll(); BarState.settingsPage("look") } }
    }
}
