import QtQuick
import qs.services
import qs.modules.bars

// A quiet ornament in the wallpaper's colour. A click gives it another number of petals; it turns while the pointer is on it.
Item {
    id: root
    readonly property var kinds: [{ n: 8, d: 0.46, p: true }, { n: 5, d: 0.16 }, { n: 12, d: 0.06 }, { n: 4, d: 0.2 }, { n: 20, d: 0.05 }, { n: 1, d: 0 }]
    property int kind: 0
    implicitWidth: 200; implicitHeight: 200
    Blob {
        id: blob
        anchors { fill: parent; margins: 22 } bumps: root.kinds[root.kind].n; depth: root.kinds[root.kind].d; petals: root.kinds[root.kind].p ?? false; color: WallustTheme.accent
        Behavior on depth { enabled: BarStyle.motion !== "off"; NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }
        RotationAnimator on rotation { running: over.hovered && BarStyle.motion !== "off"; from: blob.rotation; to: blob.rotation + 360; duration: 24000; loops: Animation.Infinite }
    }
    HoverHandler { id: over }
    TapHandler { onTapped: root.kind = (root.kind + 1) % root.kinds.length }
}
