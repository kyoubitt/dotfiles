import QtQuick

// The one soft light in a bar tab: it slides to the icon under the pointer, and rests on the one whose panel is open.
Item {
    id: root
    property Item hot: null
    property Item open: null
    // the item owns the whole tab (the clock): the glass itself lights up, not a pill in it
    readonly property bool whole: at?.whole ?? false
    property color light: !whole || at === open ? "transparent" : Qt.alpha(BarStyle.text, 0.13)    // open: one sheet, one colour
    Behavior on light { ColorAnimation { duration: BarStyle.motionFast } }
    readonly property Item at: hot ?? open
    // where an item sits in here, following every move on the way up
    function along(item): real { let x = 0; while (item && item !== root.parent) { x += item.x; item = item.parent } return x }
    property real toX: 0
    property real toW: 0
    Binding { target: root; property: "toX"; value: root.along(root.at); when: root.at !== null; restoreMode: Binding.RestoreNone }
    Binding { target: root; property: "toW"; value: root.at?.width ?? 0; when: root.at !== null; restoreMode: Binding.RestoreNone }
    function hover(item, on: bool): void { if (on) hot = item; else if (hot === item) hot = null }
    function mark(item, on: bool): void { if (on) open = item; else if (open === item) open = null }
    Rectangle {
        x: root.toX; width: root.toW; height: root.height - 8; y: 4
        radius: Math.min(height / 2, BarStyle.radiusMedium)
        color: root.at === root.open ? BarStyle.pressFill : BarStyle.hoverFill
        opacity: root.at && !root.whole ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: BarStyle.motionFast } }
        // appears where it is needed, and slides from there
        Behavior on x { enabled: root.lit; NumberAnimation { duration: BarStyle.ms(170); easing.type: BarStyle.settle; easing.overshoot: 0.6 } }
        Behavior on width { enabled: root.lit; NumberAnimation { duration: BarStyle.ms(170); easing.type: Easing.OutCubic } }
    }
    property bool lit: false
    onAtChanged: if (at) Qt.callLater(() => root.lit = root.at !== null); else lit = false
}
