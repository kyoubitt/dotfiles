import QtQuick
import qs.services.deferred

// The song as a few round bars about a middle line. They listen to the shared cava process only while `live`; at rest
// they are dots.
Item {
    id: root

    property int count: 5
    property bool live: visible
    property color color: BarStyle.accent
    property int thick: 3
    property int request: -1
    implicitWidth: count * (thick + 2) - 2
    implicitHeight: 18

    onLiveChanged: follow()
    Component.onCompleted: follow()
    Component.onDestruction: if (request >= 0) CavaService.unsubscribe(request)
    function follow(): void {
        if (live && request < 0) request = CavaService.subscribe(root.count * 2)
        else if (!live && request >= 0) { CavaService.unsubscribe(request); request = -1 }
    }
    Repeater {
        model: root.count
        delegate: Rectangle {
            required property int index
            // the low notes in the middle, the high ones at the sides
            readonly property int band: Math.abs(index - Math.floor(root.count / 2)) * 2 + (index > root.count / 2 ? 1 : 0)
            readonly property real level: root.live ? Math.max(0, Math.min(1, (CavaService.points[band] ?? 0) / CavaService.normalizationCeiling)) : 0
            width: root.thick; radius: width / 2; color: root.color
            height: Math.max(root.thick, root.height * level)
            x: index * (root.thick + 2); y: (root.height - height) / 2
            Behavior on height { NumberAnimation { duration: 90 } }
        }
    }
}
