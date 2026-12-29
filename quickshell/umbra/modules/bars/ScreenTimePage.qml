import QtQuick
import qs.modules.common.widgets
import qs.modules.common
import qs.services

// Settings > You > Screen time: the last seven days as bars, press one for its apps. The numbers are ScreenTime's.
Column {
    id: root
    spacing: 18
    property int back: 0                                    // days ago
    readonly property var week: { void ScreenTime.days; return [6, 5, 4, 3, 2, 1, 0].map(n => { const d = new Date(); d.setHours(12, 0, 0, 0); d.setDate(d.getDate() - n); const k = ScreenTime.key(d.getTime()); return { n: n, d: d, k: k, s: ScreenTime.total(k) } }) }
    readonly property var day: week.find(w => w.n === back) ?? week[6]
    readonly property var apps: { void ScreenTime.days; return ScreenTime.apps(day.k) }
    readonly property real most: Math.max(1, ...week.map(w => w.s))
    readonly property var full: week.filter(w => w.n > 0 && w.s > 60)          // days to compare with
    property bool all: false
    Component.onCompleted: ScreenTime.settle()
    Timer { interval: 20000; repeat: true; running: root.visible; onTriggered: ScreenTime.settle() }

    Row {
        width: parent.width
        Column {
            width: parent.width; spacing: 2
            BarText { text: ScreenTime.said(root.day.s); font.pixelSize: BarStyle.px(30); font.weight: Font.Bold }
            BarText {
                color: BarStyle.subtext
                text: (root.back === 0 ? "Today" : root.back === 1 ? "Yesterday" : Qt.formatDate(root.day.d, "dddd d MMMM"))
                    + (root.full.length > 1 ? ". Usually " + ScreenTime.said(root.full.reduce((a, w) => a + w.s, 0) / root.full.length) + " a day" : "")
            }
        }
    }
    Row {
        id: bars
        width: parent.width; height: 168; spacing: 8
        Repeater {
            model: 7
            delegate: Item {
                id: bar
                required property int index
                readonly property var w: root.week[index]
                readonly property bool on: root.back === w.n
                width: (bars.width - 48) / 7; height: 168
                Rectangle { width: parent.width; height: 134; radius: BarStyle.radiusMedium; color: hov.hovered ? BarStyle.cardHigh : BarStyle.card; Behavior on color { ColorAnimation { duration: BarStyle.motionFast } } }
                Rectangle {
                    property real grown: 0
                    Component.onCompleted: grown = 1
                    Behavior on grown { NumberAnimation { duration: BarStyle.motionSlow; easing.type: Easing.OutCubic } }
                    width: parent.width; radius: Math.min(BarStyle.radiusMedium, height / 2); height: bar.w.s > 0 ? Math.max(6, Math.round(134 * bar.w.s / root.most * grown)) : 0; y: 134 - height
                    color: bar.on ? BarStyle.accent : Qt.alpha(BarStyle.accent, 0.38)
                    Behavior on color { ColorAnimation { duration: BarStyle.motionFast } }
                }
                BarText { anchors.horizontalCenter: parent.horizontalCenter; y: 142; text: bar.w.n === 0 ? "Today" : Qt.formatDate(bar.w.d, "ddd"); color: bar.on ? BarStyle.text : BarStyle.subtext; font.weight: bar.on ? Font.DemiBold : Font.Medium }
                HoverHandler { id: hov; cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: { root.back = bar.w.n; root.all = false } }
            }
        }
    }
    Column {
        width: parent.width; spacing: 4
        Repeater {
            model: root.all ? root.apps : root.apps.slice(0, 7)
            delegate: Item {
                id: line
                required property var modelData
                width: parent.width; height: 48
                SmartAppIcon { y: 6; icon: AppSearch.windowIcon(line.modelData.app, ""); iconSize: 32 }
                BarText { x: 46; y: 4; width: parent.width - 46 - spent.width - 12; elide: Text.ElideRight; font.weight: Font.DemiBold
                    text: AppSearch.windowName(line.modelData.app, "") }
                BarText { id: spent; anchors.right: parent.right; y: 4; color: BarStyle.subtext; text: ScreenTime.said(line.modelData.s) }
                Rectangle { x: 46; y: 32; width: parent.width - 46; height: 6; radius: 3; color: BarStyle.card
                    Rectangle { width: Math.max(6, parent.width * line.modelData.s / Math.max(1, root.apps[0]?.s ?? 1)); height: 6; radius: 3; color: BarStyle.accent } }
            }
        }
        BarText { visible: root.apps.length === 0; text: !ScreenTime.on ? "Not counting. Switch it on below." : root.back === 0 ? "Nothing yet. It counts the app in front." : "Nothing on this day"; color: BarStyle.subtext }
        BarButton { visible: root.apps.length > 7; tone: "plain"; width: moreText.width + 28; height: 34; radius: 17; onTapped: root.all = !root.all
            BarText { id: moreText; anchors.centerIn: parent; text: root.all ? "Show fewer" : "Show " + (root.apps.length - 7) + " more" } }
    }
}
