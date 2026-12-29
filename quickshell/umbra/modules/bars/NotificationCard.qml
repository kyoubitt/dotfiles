import QtQuick
import Quickshell
import Quickshell.Widgets
import qs.services

// One message: picture or app icon, who, what, and its buttons. The bar shows it as the panel under the clock.
Item {
    id: root

    property var notif: null
    property int more: 0                 // how many wait behind it
    property int bodyLines: 3
    property var aside: null             // shown beside the title in place of the app's name
    readonly property var buttons: (notif?.actions ?? []).filter(a => a.identifier !== "default" && a.text !== "").slice(0, 3)
    readonly property string picture: {
        const i = String(root.notif?.image ?? "")
        if (i.startsWith("image://icon//")) return "file://" + i.slice(13)       // a file, given as an icon
        return i !== "" && !i.startsWith("image://icon/") ? i : ""
    }
    // the shell's own word that the colours are new shows them
    readonly property bool colours: root.notif?.appName === "Umbra colours"
    readonly property string icon: {
        if (root.colours) return ""
        const own = String(root.notif?.appIcon ?? ""), name = String(root.notif?.appName ?? "")
        return (own.startsWith("file:") ? own : own !== "" ? AppSearch.getIconSource(own, "") : "") || (name !== "" ? AppSearch.getIconSource(name, "") : "")
    }
    readonly property bool urgent: String(root.notif?.urgency ?? "").toLowerCase() === "critical"
    readonly property string body: String(root.notif?.body ?? "").replace(/<img[^>]*>/gi, "").replace(/\n/g, "<br>").trim()
    // a saved picture may be gone by the time the message is read again
    readonly property bool pictured: root.picture !== "" && pic.status !== Image.Error
    signal act(string id)
    signal closed()

    implicitHeight: Math.max(48, words.height) + (buttons.length > 0 ? 34 + 14 : 0)

    // ---- picture, with the app's icon on its corner
    ClippingRectangle {
        id: face
        width: 48; height: 48; radius: BarStyle.radiusMedium
        color: root.pictured ? "transparent" : BarStyle.cardHigh
        Image { id: pic; anchors.fill: parent; source: root.picture; fillMode: Image.PreserveAspectCrop; sourceSize: Qt.size(96, 96); asynchronous: true }
        Image { id: app; visible: !root.pictured && status === Image.Ready; anchors.centerIn: parent; width: 30; height: 30; sourceSize: Qt.size(60, 60); source: !root.pictured ? root.icon : "" }
        BarIcon { visible: !root.pictured && app.status !== Image.Ready; anchors.centerIn: parent; name: root.colours ? "palette" : root.urgent ? "priority_high" : "notifications"; size: 24; fill: 1; color: root.urgent ? BarStyle.danger : BarStyle.accent }
    }
    Image { visible: root.pictured && status === Image.Ready; x: 32; y: 32; width: 20; height: 20; sourceSize: Qt.size(40, 40); source: root.pictured ? root.icon : "" }

    Column {
        id: words
        x: 64; width: parent.width - x; spacing: 2
        Item {
            width: parent.width; height: title.height
            BarText { id: title; width: Math.min(implicitWidth, parent.width - side.width - 12); elide: Text.ElideRight; textFormat: Text.PlainText; text: String(root.notif?.summary || root.notif?.appName || "").replace(/\n/g, " "); font.pixelSize: BarStyle.px(14); font.weight: Font.Bold; color: root.urgent ? BarStyle.danger : BarStyle.text }
            BarText { id: side; anchors { right: parent.right; verticalCenter: parent.verticalCenter } text: root.more > 0 ? "+" + root.more : root.colours ? "" : root.aside !== null ? root.aside : String(root.notif?.appName ?? "").slice(0, 18); font.pixelSize: BarStyle.px(11); color: root.more > 0 ? BarStyle.accent : BarStyle.faint }
        }
        BarText {
            visible: root.body !== "" && !root.colours; width: parent.width; wrapMode: Text.Wrap; elide: Text.ElideRight; maximumLineCount: root.bodyLines
            textFormat: Text.StyledText; text: root.body; color: BarStyle.subtext; linkColor: BarStyle.accent
        }
        Row {
            visible: root.colours; spacing: 7; height: 20
            Repeater { model: [WallustTheme.accent, ...WallustTheme.wallTones].slice(0, 7); delegate: Rectangle { required property var modelData; anchors.verticalCenter: parent.verticalCenter; width: 14; height: 14; radius: 7; color: modelData } }
        }
    }
    Row {
        id: row
        x: 64; anchors.bottom: parent.bottom; spacing: 8
        visible: root.buttons.length > 0
        Repeater {
            model: root.buttons
            delegate: BarButton {
                id: b
                required property var modelData
                required property int index
                tone: index === 0 ? "filled" : "tonal"
                width: Math.min((root.width - 64 - 8 * (root.buttons.length - 1)) / root.buttons.length, bt.implicitWidth + 28); height: 34
                BarText { id: bt; anchors.centerIn: parent; width: Math.min(implicitWidth, b.width - 16); elide: Text.ElideRight; text: b.modelData.text; color: b.ink; font.weight: Font.DemiBold }
                onTapped: root.act(b.modelData.identifier)
            }
        }
    }
}
