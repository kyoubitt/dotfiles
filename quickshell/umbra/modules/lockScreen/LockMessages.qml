import QtQuick
import Quickshell
import Quickshell.Widgets
import qs.services
import qs.modules.common
import qs.modules.bars

// Messages in the lock panel, one line per app: who and how many. What they say is never drawn; anyone can see this.
LockTile {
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
    readonly property int fits: Math.max(1, Math.floor((height - 52) / 54))

    Column {
        visible: !root.any; anchors.centerIn: parent; spacing: 14
        Eclipse { anchors.horizontalCenter: parent.horizontalCenter }
        BarText { anchors.horizontalCenter: parent.horizontalCenter; text: "Nothing new"; color: BarStyle.subtext }
    }
    Column {
    visible: root.any
    x: 16; y: 12; width: parent.width - 32; spacing: 8

    BarText {
        readonly property int total: root.groups.reduce((s, g) => s + g.count, 0)
        height: 22; text: total === 1 ? "1 message" : total + " messages"; color: BarStyle.subtext; font.pixelSize: BarStyle.px(13)
    }
    Repeater {
        model: ScriptModel { objectProp: "app"; values: root.any ? root.groups.slice(0, root.fits) : [] }
        delegate: Item {
            id: line
            required property var modelData
            width: parent.width; height: 46
            readonly property string icon: String(modelData.icon ?? "").startsWith("file:") ? modelData.icon : AppSearch.getIconSource(modelData.icon || modelData.app, "")
            Rectangle { id: face; width: 40; height: 40; radius: 20; color: BarStyle.cardHigh; anchors.verticalCenter: parent.verticalCenter
                BarIcon { anchors.centerIn: parent; visible: img.status !== Image.Ready; name: "notifications"; size: 20; fill: 1; color: BarStyle.accent }
                Image { id: img; anchors.centerIn: parent; width: 24; height: 24; sourceSize: Qt.size(48, 48); source: line.icon } }
            Column {
                x: 52; width: parent.width - x - (count.visible ? 34 : 0); anchors.verticalCenter: parent.verticalCenter
                BarText { width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText; text: line.modelData.from || line.modelData.app; font.weight: Font.DemiBold }
                BarText { width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText; text: line.modelData.app; color: BarStyle.subtext; font.pixelSize: BarStyle.px(12) }
            }
            Rectangle { id: count; visible: line.modelData.count > 1; anchors { right: parent.right; verticalCenter: parent.verticalCenter } width: Math.max(24, cn.implicitWidth + 12); height: 24; radius: 12; color: BarStyle.cardHigh
                BarText { id: cn; anchors.centerIn: parent; text: line.modelData.count; font.pixelSize: BarStyle.px(12); font.weight: Font.DemiBold } }
        }
    }
}
}
