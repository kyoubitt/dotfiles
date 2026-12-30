import QtQuick
import qs.services
import qs.modules.common

// Messages on the lock screen: how many wait. From whom and what is never drawn; anyone can see this.
LockFact {
    readonly property int count: { Notifications.revision; return Notifications.list.filter(n => !!n?.appName).length }
    visible: (Config.options?.lock?.showNotifications ?? true) && count > 0
    icon: "notifications"; text: count
}
