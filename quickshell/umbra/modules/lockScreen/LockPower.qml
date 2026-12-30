import QtQuick
import qs.modules.common
import qs.modules.bars
import qs.modules.sessionScreen

// The power button in the corner of the locked screen, as on the login screen. Above it three lines, each held to act.
Item {
    id: root
    property bool shown: false
    property bool open: false
    property ShaderEffectSource backdrop
    property real k: 1
    signal run(string kind)
    onShownChanged: if (!shown) open = false
    readonly property bool on: shown && (Config.options?.bars?.lock?.power ?? true)
    width: 236 * k; height: 56 * k
    opacity: on ? 1 : 0; visible: opacity > 0
    Behavior on opacity { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
    property real out: open ? 1 : 0
    Behavior on out { NumberAnimation { duration: BarStyle.ms(200); easing.type: Easing.OutCubic } }

    Column {
        id: lines
        anchors { right: parent.right; bottom: button.top; bottomMargin: 8 * root.k } spacing: 8 * root.k
        opacity: root.out; visible: root.out > 0.01; transform: Translate { y: 16 * (1 - root.out) }
        Repeater {
            model: [{ k: "sleep", i: "bedtime", t: "Sleep", w: 2 }, { k: "restart", i: "restart_alt", t: "Restart", w: 2.2 }, { k: "off", i: "power_settings_new", t: "Shut down", w: 3.6 }]
            delegate: HoldTile {
                id: line
                required property var modelData
                k: root.k; width: root.width; height: 56 * k; backdrop: root.backdrop; origin: Qt.point(root.x, root.y + lines.y + y + 16 * (1 - root.out))
                icon: modelData.i; label: modelData.t; weight: modelData.w; tone: modelData.k === "off" ? ScreenColors.red : ScreenColors.mid
                onActivated: { root.run(modelData.k); again.restart() }
                Timer { id: again; interval: 600; onTriggered: line.reset() }
            }
        }
    }
    Rectangle {
        id: button
        anchors.right: parent.right; width: 56 * root.k; height: width; color: "transparent"
        LockGlass { anchors.fill: parent; k: root.k; backdrop: root.backdrop; bright: over.hovered; origin: Qt.point(root.x + button.x, root.y) }
        BarIcon { anchors.centerIn: parent; name: root.open ? "close" : "power_settings_new"; size: Math.round(24 * root.k); color: root.open ? ScreenColors.mid : ScreenColors.red }
        HoverHandler { id: over; cursorShape: Qt.PointingHandCursor }
        MouseArea { anchors.fill: parent; onClicked: root.open = !root.open }
    }
}
