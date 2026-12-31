import QtQuick
import qs.modules.music

// A popup in the middle of the window over a dimmed page. A click outside asks to close it.
Item {
    id: root
    property bool shown: false
    default property alias content: box.data
    property alias box: box
    property real fromTop: -1                     // from the top edge instead of the middle
    signal closed()
    anchors.fill: parent
    visible: opacity > 0.01
    opacity: shown ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: OrbitStyle.fast } }
    Rectangle { anchors.fill: parent; color: OrbitStyle.scrim }
    MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; hoverEnabled: true; onPressed: root.closed(); onWheel: w => w.accepted = true }
    Popup { id: box; x: Math.round((root.width - width) / 2); y: root.fromTop >= 0 ? root.fromTop : Math.round((root.height - height) / 2) }
}
