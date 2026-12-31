import QtQuick
import qs.services
import qs.modules.common
import qs.modules.bars

// What the computer is doing: three rings in one another and the disk below. Read only while the card can be seen.
CardFrame {
    id: root
    implicitWidth: 366; implicitHeight: 176
    property bool held: false
    function look(): void { if (visible === held) return; held = visible; if (held) ResourceUsage.keepAlive(); else ResourceUsage.releaseKeepAlive() }
    onVisibleChanged: look()
    Component.onCompleted: look()
    Component.onDestruction: if (held) ResourceUsage.releaseKeepAlive()
    readonly property color leaf: WallustTheme.wallTones[1] ?? Appearance.third
    function tone(v: real, usual: color): color { return v > 0.85 ? BarStyle.danger : usual }
    readonly property var loads: [
        { name: "CPU", level: ResourceUsage.cpuUsage, tone: tone(ResourceUsage.cpuUsage, BarStyle.accent) },
        { name: "RAM", level: ResourceUsage.memoryUsedPercentage, tone: tone(ResourceUsage.memoryUsedPercentage, leaf) },
        { name: "GPU", level: ResourceUsage.gpuUsage, tone: tone(ResourceUsage.gpuUsage, BarStyle.accent) }]
    Item {
        id: rings
        anchors.verticalCenter: parent.verticalCenter; width: 126; height: 126
        Repeater {
            model: 3
            Arc { required property int index; anchors.centerIn: parent; width: 126 - index * 31; height: width; thick: 11; level: root.loads[index].level; color: root.loads[index].tone }
        }
    }
    Item {
        anchors { left: rings.right; leftMargin: 20; right: parent.right; top: parent.top; bottom: parent.bottom }
        Repeater {
            model: 3
            Column {
                id: one
                required property int index
                readonly property var it: root.loads[index]
                x: index * 64
                CardFigure { text: Math.round(one.it.level * 100); unit: "%"; size: 25; color: one.it.tone }
                Row {
                    spacing: 6
                    Rectangle { anchors.verticalCenter: parent.verticalCenter; width: 8; height: 8; radius: 4; color: one.it.tone }
                    CardLabel { text: one.it.name }
                }
            }
        }
        CardLabel { anchors { bottom: bar.top; bottomMargin: 3 } text: "Disk" }
        CardFigure { anchors { right: parent.right; bottom: bar.top } text: Math.round(ResourceUsage.diskUsedPercentage * 100); unit: "%"; size: 17 }
        Rectangle {
            id: bar
            anchors.bottom: parent.bottom; width: parent.width; height: 7; radius: 3.5; color: BarStyle.track
            Rectangle { width: Math.max(7, parent.width * ResourceUsage.diskUsedPercentage); height: 7; radius: 3.5; color: Qt.alpha(BarStyle.text, 0.72) }
        }
    }
}
