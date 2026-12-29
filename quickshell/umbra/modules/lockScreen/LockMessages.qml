import QtQuick
import Quickshell
import qs.services
import qs.modules.common
import qs.modules.bars

// Messages on the lock screen, one line per app: who and how many. What they say is never drawn; anyone can see this.
Item {
    id: root
    readonly property bool allowed: Config.options?.lock?.showNotifications ?? true
    readonly property var groups: {
        Notifications.revision
        const by = {}, out = []
        for (const n of [...Notifications.list].reverse()) {
            if (!n?.appName) continue
            if (!by[n.appName]) { by[n.appName] = { app: n.appName, icon: n.appIcon, from: n.summary, count: 0 }; out.push(by[n.appName]) }
            by[n.appName].count++
        }
        return out
    }
    readonly property bool any: allowed && groups.length > 0
    readonly property int fits: Math.max(1, Math.floor((height - 26) / 58))
    implicitHeight: 34 + groups.length * 58 - 8
    // alone on their side they take the room there is
    readonly property int each: Math.max(50, Math.min(76, Math.floor((height - 26) / Math.max(1, groups.length)) - 8))

    BarText {
        readonly property int total: root.groups.reduce((s, g) => s + g.count, 0)
        text: total === 1 ? "1 message" : total + " messages"; font.pixelSize: BarStyle.px(17); font.weight: Font.Bold
    }
    Column {
        y: 34; width: parent.width; spacing: 8
        Repeater {
            model: ScriptModel { objectProp: "app"; values: root.any ? root.groups.slice(0, root.fits) : [] }
            delegate: Item {
                id: line
                required property var modelData
                width: parent.width; height: root.each
                readonly property string icon: String(modelData.icon ?? "").startsWith("file:") ? modelData.icon : AppSearch.getIconSource(modelData.icon || modelData.app, "")
                BarIcon { x: 4; anchors.verticalCenter: parent.verticalCenter; visible: img.status !== Image.Ready; name: "notifications"; size: 28; fill: 1; color: BarStyle.accent }
                Image { id: img; anchors.verticalCenter: parent.verticalCenter; width: 36; height: 36; sourceSize: Qt.size(72, 72); source: line.icon }
                Column {
                    x: 50; width: parent.width - x - (count.visible ? 40 : 0); anchors.verticalCenter: parent.verticalCenter
                    BarText { width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText; text: line.modelData.from || line.modelData.app; font.pixelSize: BarStyle.px(15); font.weight: Font.DemiBold }
                    BarText { width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText; text: line.modelData.app; color: BarStyle.subtext; font.pixelSize: BarStyle.px(13) }
                }
                BarText { id: count; visible: line.modelData.count > 1; anchors { right: parent.right; rightMargin: 4; verticalCenter: parent.verticalCenter } text: line.modelData.count; font.pixelSize: BarStyle.px(17); font.weight: Font.Bold; color: BarStyle.accent }
            }
        }
    }
}
