import QtQuick
import Quickshell.Widgets
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.bars
import qs.modules.desktopWidgets

// The round picture in front of a banner: what the message brought, else its app's icon, else a sign that fits its words.
Item {
    id: root
    property var note: null
    property bool alone: true
    property bool urgent: false
    width: 38; height: 38

    readonly property string brought: String(note?.image ?? "")
    readonly property string picture: alone && !brought.startsWith("image://icon/") ? brought : ""
    readonly property string named: String(note?.appIcon ?? "").trim() || (brought.startsWith("image://icon/") ? brought.slice(13) : "")
    readonly property var signs: [
        [/screenshot/i, "screenshot_monitor"], [/record/i, "screen_record"], [/battery|power/i, "power"], [/restart|reboot/i, "restart_alt"], [/update/i, "update"],
        [/install/i, "download"], [/config|settings/i, "settings"], [/music|song/i, "queue_music"], [/timer|alarm|time/i, "schedule"], [/^file|copied|folder/i, "folder"], [/could ?n.t|unable|failed/i, "error"]
    ]
    readonly property string sign: signs.find(s => s[0].test(note?.summary ?? ""))?.[1] ?? (urgent ? "priority_high" : "chat")

    Blob { anchors.fill: parent; visible: root.urgent; bumps: 10; depth: 0.07; color: Appearance.alarmPlate }
    Rectangle { anchors.fill: parent; visible: !root.urgent; radius: width / 2; color: BarStyle.accentContainer }
    BarIcon { anchors.centerIn: parent; visible: !app.visible && face.status !== Image.Ready; name: root.sign; size: 22; color: root.urgent ? Appearance.alarmInk : BarStyle.inkOnAccentContainer }
    AppIcon { id: app; anchors.centerIn: parent; visible: root.named !== "" && root.picture === ""; iconSize: 30; icon: root.named }
    ClippingRectangle {
        anchors.fill: parent; visible: face.status === Image.Ready; radius: width / 2; color: "transparent"
        Image { id: face; anchors.fill: parent; source: root.picture; sourceSize: Qt.size(76, 76); fillMode: Image.PreserveAspectCrop; asynchronous: true; cache: false }
    }
    AppIcon { visible: face.status === Image.Ready && root.named !== ""; anchors { right: parent.right; bottom: parent.bottom } iconSize: 18; icon: root.named }
}
