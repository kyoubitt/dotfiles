import QtQuick
import Quickshell
import qs
import qs.services

// Under the panel's own header: the time and date on the left, settings / lock / session as one capsule on the right
// (the button group of end-4's sidebar). The picture, name and uptime live in the header row above.
Item {
    id: root

    height: 64

    Column {
        anchors.verticalCenter: parent.verticalCenter
        spacing: 0
        BarText { text: DateTime.time; font.family: BarStyle.displayFont; font.pixelSize: BarStyle.px(36); font.weight: BarStyle.displayWeight }
        BarText { text: Qt.formatDate(DateTime.clock.date, "dddd, d MMMM"); color: BarStyle.subtext; font.pixelSize: BarStyle.px(12) }
    }

    Row {
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        spacing: 8
        PanelButton { tone: "tonal"; size: 42; iconSize: 20; icon: "settings"; tip: "Settings"; onTapped: { BarState.closeAll(); Quickshell.execDetached(["qs", "ipc", "--pid", String(Quickshell.processId), "call", "settings", "open"]) } }
        PanelButton { tone: "tonal"; size: 42; iconSize: 20; icon: "lock"; tip: "Lock"; onTapped: { BarState.closeAll(); Quickshell.execDetached(["qs", "ipc", "--pid", String(Quickshell.processId), "call", "lockScreen", "lock"]) } }
        PanelButton { tone: "filled"; size: 42; iconSize: 20; icon: "power_settings_new"; tip: "Session"; onTapped: { BarState.closeAll(); GlobalStates.sessionOpen = true } }
    }
}
