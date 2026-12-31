import QtQuick
import Quickshell
import Quickshell.Widgets
import qs.services
import qs.modules.common
import qs.modules.bars
import qs.modules.desktopWidgets

// What one app has to say. Closed it is two lines; a click opens every message with its buttons. Pulled aside, or with a
// middle click, it is thrown away. The pointer on it stops the clock.
Item {
    id: root
    required property string app
    readonly property var notes: Notifications.popupList.filter(n => n && n.appName === app).slice().reverse()
    // what it still shows while it leaves
    property var kept: []
    onNotesChanged: if (notes.length > 0) kept = notes
    readonly property var newest: kept[0] ?? null
    readonly property bool many: kept.length > 1
    readonly property bool urgent: kept.some(n => n?.urgency === "Critical")
    property bool open: false
    readonly property color soft: Qt.alpha(BarStyle.text, 0.6)
    property real age: 0
    Timer { interval: 20000; repeat: true; running: true; triggeredOnStart: true; onTriggered: root.age = Date.now() }

    function throwAway(way: int): void { leaving.to = way * (width + 20); leaving.start() }
    NumberAnimation { id: leaving; target: body; property: "x"; duration: BarStyle.ms(160); easing.type: Easing.OutCubic; onFinished: { for (const n of root.kept.slice()) Notifications.discardNotification(n.notificationId) } }
    function plain(n: var): string { return String(n?.body ?? "").replace(/<img[^>]*>/gi, "").replace(/\n/g, " ").trim() }

    height: open ? words.height + 20 : Math.min(80, words.height + 20)
    clip: true

    HoverHandler { onHoveredChanged: { if (hovered) for (const n of root.kept) Notifications.cancelTimeout(n.notificationId) } }
    Item {
        id: body
        width: parent.width; height: parent.height
        opacity: 0
        Component.onCompleted: { arrive.start() }
        ParallelAnimation {
            id: arrive
            NumberAnimation { target: body; property: "opacity"; to: 1; duration: BarStyle.ms(160) }
            NumberAnimation { target: body; property: "x"; from: 24; to: 0; duration: BarStyle.ms(160); easing.type: Easing.OutCubic }
        }
        NumberAnimation { id: back; target: body; property: "x"; to: 0; duration: BarStyle.ms(180); easing.type: Easing.OutBack }
        DragHandler {
            target: null; yAxis.enabled: false
            onActiveTranslationChanged: if (active) body.x = activeTranslation.x
            onActiveChanged: if (active) back.stop(); else if (Math.abs(body.x) > 40) root.throwAway(Math.sign(body.x)); else back.start()
        }
        TapHandler { acceptedButtons: Qt.LeftButton | Qt.RightButton; onTapped: root.open = !root.open }
        TapHandler { acceptedButtons: Qt.MiddleButton; onTapped: root.throwAway(1) }

        BannerFace { x: 10; y: 10; note: root.newest; alone: !root.many; urgent: root.urgent }

        Column {
            id: words
            x: 58; y: 10; width: root.width - 68
            Item {
                width: parent.width; height: 21
                BarText {
                    anchors.verticalCenter: parent.verticalCenter; width: when.x - 8; elide: Text.ElideRight; textFormat: Text.PlainText
                    text: root.many ? root.app : root.newest?.summary ?? ""
                    color: root.many ? soft : BarStyle.text; font.pixelSize: BarStyle.px(root.many ? 12 : 14)
                }
                BarText { id: when; anchors { right: fold.left; rightMargin: 10; verticalCenter: parent.verticalCenter } text: Notifications.ago(root.newest?.time ?? 0, root.age); color: root.soft; font.pixelSize: BarStyle.px(12) }
                BarButton {
                    id: fold
                    tone: "plain"
                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                    width: Math.max(30, hint.width + 14); height: 21; radius: height / 2
                    onTapped: root.open = !root.open
                    Row {
                        id: hint
                        anchors.centerIn: parent; spacing: 3
                        BarText { visible: root.many; anchors.verticalCenter: parent.verticalCenter; text: root.kept.length; font.pixelSize: BarStyle.px(12) }
                        BarIcon { anchors.verticalCenter: parent.verticalCenter; name: "keyboard_arrow_down"; size: 16; rotation: root.open ? 180 : 0; Behavior on rotation { NumberAnimation { duration: BarStyle.ms(160) } } }
                    }
                }
            }
            // closed
            Repeater {
                model: root.open ? [] : root.kept.slice(0, 2)
                delegate: Item {
                    id: line
                    required property var modelData
                    required property int index
                    width: words.width; height: 22; opacity: index === 1 && root.kept.length > 2 ? 0.5 : 1
                    BarText { id: head; visible: root.many; width: Math.min(implicitWidth, parent.width * 0.85); elide: Text.ElideRight; textFormat: Text.PlainText; text: line.modelData?.summary ?? ""; font.pixelSize: BarStyle.px(14) }
                    BarText { x: root.many ? head.width + 5 : 0; width: parent.width - x; elide: Text.ElideRight; maximumLineCount: 1; textFormat: Text.StyledText; text: root.plain(line.modelData); color: root.soft; font.pixelSize: BarStyle.px(14) }
                }
            }
            // open
            Repeater {
                model: root.open ? root.kept : []
                delegate: BannerNote { required property var modelData; width: words.width; note: modelData; card: root.many }
            }
        }
    }
}
