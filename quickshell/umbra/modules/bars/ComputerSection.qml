import QtQuick
import qs
import qs.services

// Four rings: processor, memory, heat and disk. They are only read while they can be seen; a click opens the system monitor.
Item {
    id: root
    property bool watching: false
    implicitHeight: 104
    property bool held: false
    onWatchingChanged: look()
    Component.onCompleted: look()
    Component.onDestruction: if (held) ResourceUsage.releaseKeepAlive()
    function look(): void { if (watching === held) return; held = watching; if (held) ResourceUsage.keepAlive(); else ResourceUsage.releaseKeepAlive() }

    BarHoverFill { anchors.fill: parent; radius: BarStyle.radiusMedium; hovered: hh.hovered; pressed: area.pressed }
    Row {
        y: 6
        Repeater {
            model: [{ i: "memory", t: "Processor", l: ResourceUsage.cpuUsage, v: "" }, { i: "memory_alt", t: "Memory", l: ResourceUsage.memoryUsedPercentage, v: "" },
                { i: "thermostat", t: "Heat", l: ResourceUsage.tempPercentage, v: Math.round(ResourceUsage.cpuTemp) + "°" }, { i: "hard_drive", t: "Disk", l: ResourceUsage.diskUsedPercentage, v: "" }]
            delegate: Item {
                id: cell
                required property var modelData
                width: root.width / 4; height: 94
                StatRing { id: ring; anchors.horizontalCenter: parent.horizontalCenter; size: 54; stroke: 5; icon: cell.modelData.i; level: cell.modelData.l; value: cell.modelData.v || Math.round(cell.modelData.l * 100) + "%" }
                BarText { anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom } text: cell.modelData.t; font.pixelSize: BarStyle.px(11); color: BarStyle.subtext }
            }
        }
    }
    HoverHandler { id: hh; cursorShape: Qt.PointingHandCursor }
    MouseArea { id: area; anchors.fill: parent; onClicked: { BarState.sidebar = ""; GlobalStates.barPopup = { kind: "sysmon", tab: "", x: 0, side: "" } } }
}
