import QtQuick
import Quickshell
import Quickshell.Widgets
import qs
import qs.services
import qs.modules.bars

// Good morning, with your picture, the computer's name, the weather, and the keys to leave it.
CardFrame {
    id: root
    implicitWidth: 380; implicitHeight: 176
    readonly property int hour: DateTime.clock.date.getHours()
    ClippingRectangle {
        id: face
        anchors.verticalCenter: parent.verticalCenter; width: 84; height: 84; radius: 42; color: BarStyle.cardHigh
        BarText { anchors.centerIn: parent; visible: pic.status !== Image.Ready; text: SystemInfo.displayName.charAt(0).toUpperCase(); font.pixelSize: BarStyle.px(36); font.weight: Font.DemiBold }
        Image { id: pic; anchors.fill: parent; source: "file://" + Quickshell.env("HOME") + "/.face"; sourceSize: Qt.size(168, 168); fillMode: Image.PreserveAspectCrop; asynchronous: true }
    }
    Column {
        anchors { left: face.right; leftMargin: 16; right: parent.right }
        CardLabel { lit: true; text: root.hour < 5 ? "Good night" : root.hour < 12 ? "Good morning" : root.hour < 18 ? "Good afternoon" : "Good evening" }
        BarText { width: parent.width; elide: Text.ElideRight; text: SystemInfo.displayName; font.pixelSize: BarStyle.px(21); font.weight: Font.DemiBold }
        CardLabel { width: parent.width; elide: Text.ElideRight; text: SystemInfo.distroId + " · " + "On for " + DateTime.uptime }
    }
    Row {
        anchors { left: face.right; leftMargin: 16; verticalCenter: keys.verticalCenter } spacing: 6
        BarIcon { anchors.verticalCenter: parent.verticalCenter; name: Weather.icon(Weather.data.wCode, Weather.isNightNow()); size: 18; fill: 1; color: BarStyle.accent }
        CardLabel { anchors.verticalCenter: parent.verticalCenter; text: Weather.data.temp }
    }
    Row {
        id: keys
        anchors { right: parent.right; bottom: parent.bottom } spacing: 6
        PanelButton { size: 32; radius: 16; iconSize: 18; solid: true; icon: "lock"; tip: "Lock"; onTapped: Quickshell.execDetached(["loginctl", "lock-session"]) }
        PanelButton { size: 32; radius: 16; iconSize: 18; solid: true; icon: "settings"; tip: "Settings"; onTapped: GlobalStates.settingsOpen = true }
        PanelButton { size: 32; radius: 16; iconSize: 18; icon: "power_settings_new"; tip: "Power"; onTapped: GlobalStates.sessionOpen = true }
    }
}
