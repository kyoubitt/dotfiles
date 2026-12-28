import QtQuick
import Quickshell
import qs.services

// The bell's popup: every message that came in, newest first. Swipe one away or press its cross; the bell in the corner
// mutes them all.
Item {
    id: root

    readonly property int pad: 18
    property bool rules: false                 // the gear: which app may do what
    readonly property real contentHeight: rules ? Math.min(640, 62 + ruleBox.contentHeight + pad) : Math.min(640, 62 + (list.count === 0 ? 150 : list.contentHeight + pad))
    Component.onCompleted: { Notifications.ensureInitialized(); Notifications.markAllRead() }

    BarText { x: root.pad + 4; y: 18; text: root.rules ? "Who may interrupt" : "Messages"; font.pixelSize: BarStyle.px(17); font.weight: Font.DemiBold }
    Row {
        anchors { right: parent.right; rightMargin: root.pad - 4 } y: 14; spacing: 4
        BarButton {
            visible: list.count > 0 && !root.rules; tone: "plain"; width: clearText.implicitWidth + 24; height: 34; radius: 17
            BarText { id: clearText; anchors.centerIn: parent; text: "Clear all"; color: BarStyle.subtext }
            onTapped: Notifications.discardAllNotifications()
        }
        PanelButton { size: 34; radius: 17; tone: "plain"; icon: root.rules ? "arrow_back" : "tune"; tip: root.rules ? "Back" : "Which apps may interrupt"; onTapped: root.rules = !root.rules }
        PanelButton { size: 34; radius: 17; toggled: Notifications.silent; icon: Notifications.silent ? "notifications_off" : "notifications"; tip: Notifications.silent ? "Muted. Click to hear them again" : "Mute"; onTapped: Notifications.toggleSilent() }
    }

    Flickable {
        id: ruleBox
        visible: root.rules
        x: root.pad; y: 62; width: parent.width - 2 * root.pad; height: parent.height - y
        contentHeight: ruleList.implicitHeight; clip: true; boundsBehavior: Flickable.StopAtBounds
        NotifRulesSection { id: ruleList; width: parent.width }
    }
    ListView {
        id: list
        visible: !root.rules
        x: root.pad; y: 62; width: parent.width - 2 * root.pad; height: parent.height - y
        clip: true; spacing: 8; boundsBehavior: Flickable.StopAtBounds; bottomMargin: root.pad
        model: ScriptModel { values: { Notifications.revision; return [...Notifications.list].reverse() } }
        add: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: BarStyle.motionNormal } }
        displaced: Transition { NumberAnimation { property: "y"; duration: BarStyle.motionNormal; easing.type: BarStyle.settle; easing.overshoot: BarStyle.give } }
        delegate: Item {
            id: entry
            required property var modelData
            property real pull: 0
            width: list.width; height: card.implicitHeight + 28
            opacity: 1 - Math.min(0.8, Math.abs(pull) / 320)
            NumberAnimation { id: back; target: entry; property: "pull"; to: 0; duration: BarStyle.motionNormal; easing.type: BarStyle.settle }
            Rectangle {
                x: entry.pull; width: parent.width; height: parent.height
                radius: BarStyle.radiusLarge; color: over.hovered ? BarStyle.cardHigh : BarStyle.card
                Behavior on color { ColorAnimation { duration: BarStyle.motionFast } }
                NotificationCard {
                    id: card
                    x: 14; y: 14; width: parent.width - 28; height: implicitHeight
                    notif: entry.modelData; bodyLines: over.hovered ? 8 : 2
                    aside: over.hovered || BarState.touch ? "" : root.ago(entry.modelData?.time ?? 0)
                    onAct: id => Notifications.attemptInvokeAction(entry.modelData.notificationId, id)
                }
                PanelButton { visible: over.hovered || BarState.touch; anchors { right: parent.right; top: parent.top; margins: 6 } tone: "plain"; size: 32; iconSize: 16; icon: "close"; onTapped: Notifications.discardNotification(entry.modelData.notificationId) }
            }
            HoverHandler { id: over }
            DragHandler {
                target: null; yAxis.enabled: false
                onActiveTranslationChanged: if (active) entry.pull = activeTranslation.x
                onActiveChanged: { if (active) { back.stop(); return } if (Math.abs(entry.pull) > 110) Notifications.discardNotification(entry.modelData.notificationId); else back.restart() }
            }
        }
    }
    function ago(t: double): string {
        const m = Math.floor((DateTime.clock.date.getTime() - t) / 60000)
        return m < 1 ? "now" : m < 60 ? m + " min" : m < 1440 ? Math.floor(m / 60) + " h" : Math.floor(m / 1440) + " d"
    }

    Column {
        visible: list.count === 0 && !root.rules
        anchors.horizontalCenter: parent.horizontalCenter; y: 84; spacing: 8
        BarIcon { anchors.horizontalCenter: parent.horizontalCenter; name: Notifications.silent ? "notifications_off" : "notifications"; size: 30; color: BarStyle.faint }
        BarText { anchors.horizontalCenter: parent.horizontalCenter; text: Notifications.silent ? "Muted" : "Nothing new"; color: BarStyle.subtext }
    }
}
