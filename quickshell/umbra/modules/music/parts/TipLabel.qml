import QtQuick
import qs.modules.music

// The one tooltip of the window: a small dark label over (or under, near the top) the hovered button, after a short
// hover. Buttons say what they do with `tip` (Hit) or MusicStore.showTip.
Item {
    id: root
    anchors.fill: parent
    readonly property var owner: MusicStore.tipOwner
    // a hover handler names its item through `target` / `parent`
    readonly property var item: owner ? (owner.mapToItem ? owner : (owner.target ?? owner.parent ?? null)) : null
    property bool ready: false
    onOwnerChanged: { ready = false; if (owner) wait.restart(); else wait.stop() }
    Timer { id: wait; interval: 450; onTriggered: { root.place(); root.ready = true } }
    property point at: Qt.point(0, 0)
    property bool below: false
    function place(): void {
        const it = root.item
        if (!it || !it.visible || it.Window.window !== root.Window.window) { root.ready = false; return }
        const p = it.mapToItem(root, it.width / 2, 0)
        root.below = p.y < 60
        root.at = root.below ? it.mapToItem(root, it.width / 2, it.height) : p
    }
    Rectangle {
        id: box
        visible: root.ready && root.item !== null && MusicStore.tipText !== ""
        opacity: visible ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 90 } }
        width: label.implicitWidth + 20; height: 32; radius: 8
        color: OrbitStyle.popup
        x: Math.max(8, Math.min(root.width - width - 8, root.at.x - width / 2))
        y: root.below ? root.at.y + 8 : root.at.y - height - 8
        Label { id: label; anchors.centerIn: parent; text: MusicStore.tipText; size: 14; elide: Text.ElideNone }
    }
}
