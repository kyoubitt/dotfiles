import QtQuick
import Quickshell
import qs.modules.bars
import "../../"

// One notification in the system popup's list (loaded by reusables/display/NotificationBox.qml, which sets the four
// properties below): picture or icon, title, text, and a close button on hover. A middle click dismisses it too.
Item {
    id: card

    property var root: null
    property var delegateWrapper: null
    property var model: null
    property bool showIcon: true

    readonly property string picture: {
        const p = String(card.model?.image || card.model?.iconPath || "")
        if (p === "") return ""
        if (p.startsWith("/")) return "file://" + p
        return p.includes("://") ? p : Quickshell.iconPath(p, true)
    }
    width: parent ? parent.width : 0
    implicitHeight: Math.max(60, words.implicitHeight + 22)
    height: implicitHeight

    Rectangle {
        anchors.fill: parent
        radius: BarStyle.radiusMedium
        color: hover.hovered ? BarStyle.cardHigh : BarStyle.card
        Behavior on color { ColorAnimation { duration: BarStyle.motionFast } }
    }
    HoverHandler { id: hover }
    TapHandler { acceptedButtons: Qt.MiddleButton; onTapped: card.delegateWrapper?.removeThisNotif() }

    Rectangle {
        id: tile
        visible: card.showIcon
        x: 12; anchors.verticalCenter: parent.verticalCenter
        width: 34; height: 34; radius: BarStyle.radiusSmall; color: BarStyle.cardHigh
        Image {
            id: pic
            anchors.centerIn: parent
            width: 20; height: 20
            source: card.picture; sourceSize: Qt.size(40, 40)
            fillMode: Image.PreserveAspectFit; asynchronous: true
        }
        BarIcon { anchors.centerIn: parent; visible: pic.status !== Image.Ready; name: "notifications"; size: 18; fill: 1; color: BarStyle.accent }
    }
    Column {
        id: words
        x: card.showIcon ? 58 : 14
        width: card.width - x - 40
        anchors.verticalCenter: parent.verticalCenter
        spacing: 2
        BarText { width: parent.width; elide: Text.ElideRight; text: card.model?.summary || card.model?.appName || ""; font.weight: Font.DemiBold }
        BarText { width: parent.width; visible: text !== ""; text: String(card.model?.body ?? "").replace(/<[^>]*>/g, ""); textFormat: Text.PlainText
            font.pixelSize: 12; color: BarStyle.subtext; wrapMode: Text.Wrap; maximumLineCount: 3; elide: Text.ElideRight }
    }
    PanelButton {
        anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
        size: 26; iconSize: 15; icon: "close"; tip: "Dismiss"
        opacity: hover.hovered ? 1 : 0
        onTapped: card.delegateWrapper?.removeThisNotif()
    }
}
