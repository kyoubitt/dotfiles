import QtQuick
import Quickshell.Bluetooth
import qs.services
import qs.modules.bars

// Four switches with their names, and the volume.
CardFrame {
    id: root
    implicitWidth: 380; implicitHeight: 226
    property var screenRef: null
    readonly property bool wifi: NetLink.iwd ? NetLink.wifiEnabled : Network.wifiEnabled
    component Key: Item {
        id: key
        property string icon; property string name; property bool on; property bool there: true
        signal tapped()
        width: (root.width - 2 * root.pad) / 4 ; height: 78; opacity: there ? 1 : 0.4
        BarButton { id: b; anchors.horizontalCenter: parent.horizontalCenter; width: 48; height: 48; radius: 24; toggled: key.on; onTapped: if (key.there) key.tapped(); BarIcon { anchors.centerIn: parent; name: key.icon; size: 22; fill: key.on ? 1 : 0; color: b.ink } }
        CardLabel { anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom } text: key.name; color: key.on ? BarStyle.text : BarStyle.subtext; font.pixelSize: BarStyle.px(11) }
    }
    Row {
        y: 26; x: -8; width: parent.width
        Key { name: "Wi-Fi"; on: root.wifi; icon: NetLink.iwd ? NetLink.icon : Network.materialSymbol; onTapped: if (NetLink.iwd) NetLink.setPowered(!root.wifi); else Network.toggleWifi() }
        Key { name: "Bluetooth"; on: BluetoothStatus.enabled; there: BluetoothStatus.available; icon: on ? "bluetooth" : "bluetooth_disabled"; onTapped: { const a = Bluetooth.defaultAdapter; if (a) a.enabled = !a.enabled } }
        Key { name: "Focus"; on: Notifications.silent; icon: on ? "do_not_disturb_on" : "do_not_disturb_off"; onTapped: Notifications.toggleSilent() }
        Key { name: "Night light"; on: BarTools.nightLight; icon: "bedtime"; onTapped: BarTools.toggleNightLight() }
    }
    Rectangle {
        id: slide
        readonly property var a: Audio.sink?.audio ?? null
        readonly property color fill: Qt.tint(BarStyle.surface, Qt.alpha(BarStyle.text, 0.85))
        y: 147; width: parent.width; height: 34; radius: 17; color: BarStyle.cardHigh; clip: true
        Rectangle { height: 34; radius: 17; color: slide.a?.muted ? BarStyle.faint : slide.fill; width: Math.max(34, parent.width * Math.max(0, Math.min(1, roll.shown))) }
        BarIcon { x: 9; anchors.verticalCenter: parent.verticalCenter; size: 18; fill: 1; name: slide.a?.muted ? "volume_off" : "volume_up"; color: BarStyle.surface }
        Roll { id: roll; value: slide.a?.volume ?? 0; onMoved: v => { if (slide.a) slide.a.volume = v } }
        MouseArea {
            anchors.fill: parent
            property real from: 0
            function put(x: real): void { if (slide.a) slide.a.volume = Math.max(0, Math.min(1, x / width)) }
            onPressed: m => { from = m.x; if (m.x > 34) put(m.x) }
            onPositionChanged: m => { if (Math.abs(m.x - from) > 3) put(m.x) }
            onClicked: m => { if (m.x <= 34 && Math.abs(m.x - from) <= 3 && slide.a) slide.a.muted = !slide.a.muted }
            onWheel: w => roll.wheel(w)
        }
    }
}
