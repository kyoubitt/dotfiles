import QtQuick
import Quickshell
import qs.services

// The bell's popup: every message that came in, by app, newest first; a press on
// "3 more" unfolds the rest. Swipe one away or press its cross; the bell in the corner
// mutes them all.
Item {
    id: root

    readonly property int pad: 18
    property bool rules: false                 // the gear: which app may do what
    readonly property real contentHeight: rules ? Math.min(640, 62 + ruleBox.contentHeight + pad) : Math.min(640, 62 + (list.count === 0 ? 190 : list.contentHeight + pad))
    Component.onCompleted: { Notifications.ensureInitialized(); Notifications.markAllRead() }

    BarText { x: root.pad + 4; y: 18; text: root.rules ? "Who may interrupt" : "Messages"; font.pixelSize: BarStyle.px(21); font.weight: Font.Bold }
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
        clip: true; spacing: 2; boundsBehavior: Flickable.StopAtBounds; bottomMargin: root.pad
        property string open: ""
        // [{ key, app, all: newest first }]
        readonly property var groups: {
            Notifications.revision
            const by = {}, out = []
            for (const n of [...Notifications.list].reverse()) { if (!n) continue; const k = n.appName || "Other"; if (!by[k]) { by[k] = { key: k, all: [] }; out.push(by[k]) } by[k].all.push(n) }
            return out
        }
        // the lines in sight: the newest of each app, and the rest of the one that is open
        model: ScriptModel {
            objectProp: "key"
            values: {
                const out = []
                for (const g of list.groups) for (let i = 0; i < (list.open === g.key ? g.all.length : 1); i++) out.push({ key: g.all[i].notificationId, n: g.all[i], app: g.key, more: i === 0 ? g.all.length - 1 : 0, below: i > 0 })
                return out
            }
        }
        add: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: BarStyle.motionNormal } }
        displaced: Transition { NumberAnimation { property: "y"; duration: BarStyle.motionNormal; easing.type: BarStyle.settle; easing.overshoot: BarStyle.give } }
        delegate: Item {
            id: entry
            required property var modelData
            readonly property var n: modelData.n
            property real pull: 0
            x: modelData.below ? 18 : 0; width: list.width - x; height: card.implicitHeight + 28 + (modelData.more > 0 ? 30 : 0)
            opacity: 1 - Math.min(0.8, Math.abs(pull) / 320)
            NumberAnimation { id: back; target: entry; property: "pull"; to: 0; duration: BarStyle.motionNormal; easing.type: BarStyle.settle }
            Rectangle {
                x: entry.pull; width: parent.width; height: parent.height
                radius: BarStyle.radiusLarge; color: over.hovered ? BarStyle.card : "transparent"
                Behavior on color { ColorAnimation { duration: BarStyle.motionFast } }
                NotificationCard {
                    id: card
                    x: 14; y: 14; width: parent.width - 28; height: implicitHeight
                    notif: entry.n; bodyLines: over.hovered ? 8 : 2
                    aside: over.hovered || BarState.touch ? "" : (entry.modelData.below || entry.modelData.app === entry.n?.summary ? "" : entry.modelData.app + ", ") + root.ago(entry.n?.time ?? 0)
                    onAct: id => Notifications.attemptInvokeAction(entry.n.notificationId, id)
                }
                MouseArea {
                    visible: entry.modelData.more > 0; x: 70; y: parent.height - 38; width: moreText.width + 40; height: 32; cursorShape: Qt.PointingHandCursor
                    readonly property bool unfolded: list.open === entry.modelData.app
                    onClicked: list.open = unfolded ? "" : entry.modelData.app
                    BarText { id: moreText; x: 8; anchors.verticalCenter: parent.verticalCenter; text: parent.unfolded ? "Fold" : entry.modelData.more + " more"; color: BarStyle.accent; font.weight: Font.DemiBold }
                    BarIcon { x: moreText.width + 12; anchors.verticalCenter: parent.verticalCenter; name: parent.unfolded ? "expand_less" : "expand_more"; size: 18; color: BarStyle.accent }
                }
                PanelButton { visible: over.hovered || BarState.touch; anchors { right: parent.right; top: parent.top; margins: 6 } tone: "plain"; size: 32; iconSize: 16; icon: "close"; onTapped: Notifications.discardNotification(entry.n.notificationId) }
            }
            HoverHandler { id: over }
            DragHandler {
                target: null; yAxis.enabled: false
                onActiveTranslationChanged: if (active) entry.pull = activeTranslation.x
                onActiveChanged: { if (active) { back.stop(); return } if (Math.abs(entry.pull) > 110) Notifications.discardNotification(entry.n.notificationId); else back.restart() }
            }
        }
    }
    function ago(t: double): string {
        const m = Math.floor((DateTime.clock.date.getTime() - t) / 60000)
        return m < 1 ? "now" : m < 60 ? m + " min" : m < 1440 ? Math.floor(m / 60) + " h" : Math.floor(m / 1440) + " d"
    }

    Column {
        visible: list.count === 0 && !root.rules
        anchors.horizontalCenter: parent.horizontalCenter; y: 74; spacing: 12
        Eclipse { anchors.horizontalCenter: parent.horizontalCenter }
        BarText { anchors.horizontalCenter: parent.horizontalCenter; text: Notifications.silent ? "Muted" : "Nothing new"; font.pixelSize: BarStyle.px(15); font.weight: Font.DemiBold; color: BarStyle.subtext }
    }
}
