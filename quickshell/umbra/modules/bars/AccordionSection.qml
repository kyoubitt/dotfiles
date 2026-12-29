import QtQuick
import qs.modules.common

// A section that folds: icon, name and one line of summary, the body opening below. It stands on the glass itself; the
// icon takes the accent and its light while it is open. Open or closed is remembered in `bars.sidebars.expanded`.
Rectangle {
    id: root

    property string name: ""
    property string icon: ""
    property string title: ""
    property string summary: ""
    // Folded to the header while sections are being dragged.
    property bool collapsed: false
    // nothing in it: the header says so and does not open
    property bool empty: false
    default property alias body: bodyHolder.data
    readonly property var expandedList: Config.options?.bars?.sidebars?.expanded ?? []
    readonly property bool open: expandedList.includes(name)
    readonly property bool expanded: open && !collapsed && !empty
    readonly property int headHeight: 54

    // The body's own implicit height, not its bounding box: that one depends on this item's size. A body that only sets
    // a height (a list) has no implicit one, so its height stands in.
    readonly property real bodyHeight: {
        const c = bodyHolder.children.length > 0 ? bodyHolder.children[0] : null
        if (!c) return 0
        return (c.implicitHeight ?? 0) > 0 ? c.implicitHeight : (c.height ?? 0)
    }
    implicitHeight: headHeight + (expanded ? bodyHeight + 12 : 0)
    radius: BarStyle.radiusMedium
    color: "transparent"
    clip: true
    Behavior on implicitHeight { NumberAnimation { duration: BarStyle.motionNormal; easing.type: Easing.BezierSpline; easing.bezierCurve: BarStyle.easeEmphasized } }

    function toggle(): void {
        const next = open ? expandedList.filter(k => k !== name) : expandedList.concat([name])
        Config.options.bars.sidebars.expanded = next
    }

    BarButton {
        id: header
        tone: "plain"
        width: parent.width; height: root.headHeight; radius: root.radius
        onTapped: if (!root.empty) root.toggle()
        Item {
            id: tile
            x: 8; anchors.verticalCenter: parent.verticalCenter
            width: 32; height: 32
            SoftLight { anchors.centerIn: parent; width: 48; height: 48; strength: 0.5; on: root.open && !root.empty }
            BarIcon { anchors.centerIn: parent; name: root.icon; size: 24; fill: 1; color: root.open && !root.empty ? BarStyle.accent : BarStyle.text }
        }
        Column {
            x: tile.x + tile.width + 12; anchors.verticalCenter: parent.verticalCenter
            width: parent.width - x - 70
            BarText { text: root.title; font.pixelSize: BarStyle.px(15); font.weight: Font.Bold; width: parent.width; elide: Text.ElideRight }
            BarText { visible: (!root.open || root.empty) && root.summary.length > 0; text: root.summary; textFormat: Text.PlainText; font.pixelSize: BarStyle.px(12); color: BarStyle.subtext; width: parent.width; elide: Text.ElideRight }
        }
        BarIcon {
            visible: !root.empty
            anchors.right: parent.right; anchors.rightMargin: 14; anchors.verticalCenter: parent.verticalCenter
            name: "expand_more"; size: 22; color: BarStyle.subtext
            rotation: root.open ? 180 : 0
            Behavior on rotation { NumberAnimation { duration: BarStyle.motionNormal; easing.type: Easing.BezierSpline; easing.bezierCurve: BarStyle.easeEmphasized } }
        }
    }
    Item {
        id: bodyHolder
        x: 8; y: root.headHeight + 2
        width: parent.width - 16
        opacity: root.expanded ? 1 : 0
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: BarStyle.motionFast } }
    }
}
