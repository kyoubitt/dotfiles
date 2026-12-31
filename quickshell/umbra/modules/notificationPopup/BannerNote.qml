import QtQuick
import Quickshell
import qs.services
import qs.modules.common
import qs.modules.bars

// A message in an open banner: all of its words, and under them close, the app's own buttons, and copy.
Item {
    id: root
    property var note: null
    property bool card: true             // several of them stand on a plate each
    readonly property int pad: card ? 8 : 0
    readonly property bool urgent: note?.urgency === "Critical"
    readonly property var buttons: [{ i: "close" }, ...(note?.actions ?? []).filter(a => a.identifier !== "default" && a.text !== ""), { i: copied ? "check" : "content_copy" }]
    property bool copied: false
    Timer { id: seen; interval: 1500; onTriggered: root.copied = false }
    height: inside.height + 2 * pad + (card ? 5 : 0)

    function act(b: var): void {
        if (b.identifier) Notifications.attemptInvokeAction(note.notificationId, b.identifier)
        else if (b.i === "close") Notifications.discardNotification(note.notificationId)
        else { Quickshell.execDetached(["wl-copy", "--", String(note?.body ?? "")]); copied = true; seen.restart() }
    }

    Rectangle { visible: root.card; y: 5; width: parent.width; height: parent.height - 5; radius: BarStyle.radiusMedium; color: root.urgent ? Qt.alpha(Appearance.second, 0.5) : Qt.alpha(Appearance.low, 0.45) }
    Column {
        id: inside
        x: root.pad; y: root.pad + (root.card ? 5 : 0); width: root.width - 2 * root.pad; spacing: 3
        BarText { visible: root.card; width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText; text: root.note?.summary ?? ""; font.pixelSize: BarStyle.px(14) }
        BarText {
            visible: text !== ""; width: parent.width; wrapMode: Text.Wrap; textFormat: Text.StyledText; color: Qt.alpha(BarStyle.text, 0.6); linkColor: BarStyle.accent; font.pixelSize: BarStyle.px(14)
            text: String(root.note?.body ?? "").replace(/<img[^>]*>/gi, "").trim().replace(/\n/g, "<br>")
            onLinkActivated: link => Qt.openUrlExternally(link)
        }
        Item { width: 1; height: 1 }
        Row {
            spacing: 4
            Repeater {
                model: root.buttons
                delegate: BarButton {
                    id: b
                    required property var modelData
                    width: (inside.width - 4 * (root.buttons.length - 1)) / root.buttons.length; height: 34; radius: BarStyle.radiusMedium
                    onTapped: root.act(modelData)
                    Rectangle { anchors.fill: parent; visible: root.urgent; radius: b.radius; color: Appearance.second }
                    BarIcon { visible: !!b.modelData.i; anchors.centerIn: parent; name: b.modelData.i ?? ""; size: 18; color: root.urgent ? Appearance.secondInk : BarStyle.text }
                    BarText { visible: !b.modelData.i; anchors.centerIn: parent; width: Math.min(implicitWidth, parent.width - 16); elide: Text.ElideRight; textFormat: Text.PlainText; text: b.modelData.text ?? ""; color: root.urgent ? Appearance.secondInk : BarStyle.text }
                }
            }
        }
    }
}
