import QtQuick
import Quickshell
import qs.services

// The notification centre: every message that came in, newest first, on the same card the bar shows. Point at one to
// remove it; the row below mutes them or clears the lot.
Item {
    id: root

    // Inside a titled section the panel is a little shorter.
    property bool compact: false
    width: 360
    height: list.count === 0 ? 150 : Math.min(compact ? 420 : 520, list.contentHeight + 44)
    Component.onCompleted: { Notifications.ensureInitialized(); Notifications.markAllRead() }

    ListView {
        id: list
        width: parent.width; height: parent.height - 44
        clip: true; spacing: 8; boundsBehavior: Flickable.StopAtBounds
        model: ScriptModel { values: { Notifications.revision; return [...Notifications.list].reverse() } }
        delegate: Rectangle {
            id: entry
            required property var modelData
            width: list.width; height: card.implicitHeight + 24
            radius: BarStyle.radiusMedium; color: BarStyle.card
            HoverHandler { id: over }
            NotificationCard {
                id: card
                x: 12; y: 12; width: parent.width - 24; height: implicitHeight
                notif: entry.modelData; bodyLines: over.hovered ? 8 : 2
                aside: over.hovered ? "" : root.ago(entry.modelData?.time ?? 0)
                onAct: id => Notifications.attemptInvokeAction(entry.modelData.notificationId, id)
            }
            PanelButton { visible: over.hovered; anchors { right: parent.right; top: parent.top; margins: 6 } tone: "plain"; size: 28; iconSize: 16; icon: "close"; onTapped: Notifications.discardNotification(entry.modelData.notificationId) }
        }
    }
    function ago(t: double): string {
        const m = Math.floor((DateTime.clock.date.getTime() - t) / 60000)
        return m < 1 ? "now" : m < 60 ? m + " min" : m < 1440 ? Math.floor(m / 60) + " h" : Math.floor(m / 1440) + " d"
    }

    Column {
        visible: list.count === 0
        anchors.horizontalCenter: parent.horizontalCenter; y: 26; spacing: 8
        BarIcon { anchors.horizontalCenter: parent.horizontalCenter; name: Notifications.silent ? "notifications_paused" : "notifications"; size: 28; color: BarStyle.faint }
        BarText { text: Notifications.silent ? "Muted" : "All caught up"; color: BarStyle.subtext }
    }

    Item {
        anchors.bottom: parent.bottom; width: parent.width; height: 36
        BarButton {
            id: mute
            toggled: Notifications.silent; width: muteRow.width + 24; height: 34
            Row { id: muteRow; anchors.centerIn: parent; spacing: 6
                BarIcon { anchors.verticalCenter: parent.verticalCenter; name: "notifications_paused"; size: 18; color: mute.ink }
                BarText { anchors.verticalCenter: parent.verticalCenter; text: Notifications.silent ? "Muted" : "Mute"; color: mute.ink } }
            onTapped: Notifications.toggleSilent()
        }
        BarButton {
            visible: list.count > 0; anchors.right: parent.right; tone: "plain"; width: clearText.implicitWidth + 24; height: 34
            BarText { id: clearText; anchors.centerIn: parent; text: "Clear all"; color: BarStyle.subtext }
            onTapped: Notifications.discardAllNotifications()
        }
    }
}
