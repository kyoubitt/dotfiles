import QtQuick
import Quickshell
import qs.modules.common
import qs.modules.bars

// Asks about programs that do the same work as the shell.
FloatingWindow {
    id: root
    property var clashes: []
    signal answered(clash: var, end: bool, always: bool)
    signal left()

    title: "Programs in the way"
    implicitWidth: 400; implicitHeight: 300
    minimumSize: Qt.size(400, 300); maximumSize: Qt.size(400, 300)
    color: Appearance.ground
    onVisibleChanged: if (!visible) left()

    BarText { x: 28; y: 14; text: "Stop conflicting programs?"; font.pixelSize: BarStyle.px(18) }
    PanelButton { anchors { right: parent.right; rightMargin: 8; top: parent.top; topMargin: 8 } tone: "plain"; size: 34; radius: 17; icon: "close"; tip: "Close"; onTapped: root.left() }
    Rectangle {
        anchors { fill: parent; margins: 8; topMargin: 48 }
        radius: BarStyle.radiusMedium; color: Appearance.low
        Column {
            x: 16; y: 14; width: parent.width - 32; spacing: 18
            Repeater {
                model: root.clashes
                delegate: Column {
                    id: one
                    required property var modelData
                    width: parent.width; spacing: 4
                    BarText { text: one.modelData.programs.join(", "); font.pixelSize: BarStyle.px(15) }
                    BarText { width: parent.width; wrapMode: Text.Wrap; text: one.modelData.why; color: BarStyle.subtext; font.pixelSize: BarStyle.px(12) }
                    Row {
                        anchors.right: parent.right; spacing: 6
                        Repeater {
                            model: ["Always", "Yes", "No"]
                            delegate: BarButton {
                                required property string modelData
                                width: word.width + 28; height: 32
                                onTapped: root.answered(one.modelData, modelData !== "No", modelData === "Always")
                                BarText { id: word; anchors.centerIn: parent; text: parent.parent.modelData }
                            }
                        }
                    }
                }
            }
        }
    }
}
