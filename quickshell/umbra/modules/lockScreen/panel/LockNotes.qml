pragma Singleton
import QtQuick
import Quickshell
import qs
import qs.services
import qs.modules.common

// Umbra's notifications in the shape serpantinum's list reads: one row per app, newest first. Only filled while the panel is
// open. The buttons of a message are left out, because they would act on the desktop behind the lock.
Singleton {
    id: root
    property ListModel groupedHistory: ListModel {}
    readonly property var liveNotifs: ({})
    readonly property bool silent: Notifications.silent
    property var seen: ({})
    property int users: 0
    function subscribe(): void { users++; rebuild() }
    function unsubscribe(): void { users--; if (users <= 0) { users = 0; groupedHistory.clear() } }

    Connections { target: GlobalStates; function onScreenLockedChanged() { if (!GlobalStates.screenLocked) { root.users = 0; root.groupedHistory.clear() } } }
    Connections { target: Notifications; enabled: root.users > 0; function onRevisionChanged() { root.rebuild() } }

    function toggleSilent(): void { Notifications.toggleSilent() }
    function dismissNotification(uid: int): void { Notifications.discardNotification(uid) }
    function dismissGroup(key: string): void { for (const n of members(key)) Notifications.discardNotification(n.uid) }
    function clearNotifications(): void { Notifications.discardAllNotifications() }
    function markAsRead(uid: int): void { seen[uid] = true }
    function markGroupRead(key: string): void { for (const n of members(key)) seen[n.uid] = true; rebuild() }
    function invokeAction(): void {}
    function resolveType(): var { return { id: "default", componentUrl: Qt.resolvedUrl("NotificationPlain.qml") } }

    function members(key: string): var {
        for (let i = 0; i < groupedHistory.count; i++) if (groupedHistory.get(i).groupKey === key) return JSON.parse(groupedHistory.get(i).itemsJson)
        return []
    }
    function iconOf(n: var): string {
        if (n.image) return n.image
        if (n.appIcon.startsWith("/")) return "file://" + n.appIcon
        return n.appIcon.includes("://") ? n.appIcon : Quickshell.iconPath(n.appIcon || (DesktopEntries.heuristicLookup(n.appName)?.icon ?? ""), true)
    }
    function rebuild(): void {
        const groups = new Map()
        const all = Config.options?.lock?.showNotifications ?? true ? Notifications.list.slice().sort((a, b) => b.time - a.time) : []
        for (const n of all) {
            const critical = n.urgency.toLowerCase() === "critical"
            const key = (n.appName || "System").toLowerCase() + (critical ? "_crit_" + n.notificationId : "")
            if (!groups.has(key)) groups.set(key, [])
            groups.get(key).push({ appName: n.appName || "System", displayName: n.appName || "System", summary: n.summary, body: n.body, iconPath: iconOf(n), image: "", imagePath: "",
                actionsJson: "[]", hasActions: false, uid: n.notificationId, timestamp: n.time, urgency: critical ? 2 : 1, read: !!seen[n.notificationId] })
        }
        for (let i = groupedHistory.count - 1; i >= 0; i--) if (!groups.has(groupedHistory.get(i).groupKey)) groupedHistory.remove(i)
        let at = 0
        for (const [key, list] of groups) {
            const row = { groupKey: key, displayName: list[0].displayName, icon: list[0].iconPath, count: list.length, unreadCount: list.filter(n => !n.read).length,
                latestSummary: list[0].summary, latestBody: list[0].body, latestTimestamp: list[0].timestamp, itemsJson: JSON.stringify(list) }
            let old = -1
            for (let j = 0; j < groupedHistory.count; j++) if (groupedHistory.get(j).groupKey === key) { old = j; break }
            if (old < 0) groupedHistory.insert(at, row)
            else { if (old !== at) groupedHistory.move(old, at, 1); groupedHistory.set(at, row) }
            at++
        }
    }
}
