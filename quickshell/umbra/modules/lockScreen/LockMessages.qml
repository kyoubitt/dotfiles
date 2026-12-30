import QtQuick
import Quickshell
import qs.services
import qs.modules.common
import qs.modules.bars

// Messages on the lock screen: which apps, and how many from each. Who wrote and what is never drawn; anyone can see this.
Row {
    id: root
    property real k: 1
    spacing: 18 * k
    readonly property bool allowed: Config.options?.lock?.showNotifications ?? true
    readonly property var groups: {
        Notifications.revision
        const by = {}, out = []
        for (const n of [...Notifications.list].reverse()) {
            if (!n?.appName) continue
            if (!by[n.appName]) { by[n.appName] = { app: n.appName, icon: n.appIcon, count: 0 }; out.push(by[n.appName]) }
            by[n.appName].count++
        }
        return out
    }
    readonly property bool any: allowed && groups.length > 0
    visible: any

    Repeater {
        model: ScriptModel { objectProp: "app"; values: root.any ? root.groups.slice(0, 4) : [] }
        delegate: Row {
            id: one
            required property var modelData
            readonly property string icon: String(modelData.icon ?? "").startsWith("file:") ? modelData.icon : AppSearch.getIconSource(modelData.icon || modelData.app, "")
            spacing: 7 * root.k
            Item {
                width: 24 * root.k; height: width; anchors.verticalCenter: parent.verticalCenter
                BarIcon { anchors.centerIn: parent; visible: img.status !== Image.Ready; name: "notifications"; size: Math.round(24 * root.k); fill: 1; color: ScreenColors.mid }
                Image { id: img; anchors.fill: parent; sourceSize: Qt.size(64, 64); source: one.icon }
            }
            LockText { anchors.verticalCenter: parent.verticalCenter; text: one.modelData.count; font.pixelSize: Math.round(19 * root.k) }
        }
    }
}
