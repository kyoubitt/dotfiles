import QtQuick
import qs.modules.common
import qs.modules.desktopWidgets

// The Widgets tab of the right panel. A tap puts a widget on the desktop and chooses it, a tap on one that is there chooses
// it, another tap takes it off. The chosen one has its place, its size and its pin above the list.
Item {
    id: root
    property var screenRef: null
    property bool live: visible
    readonly property string chosen: DesktopWidgets.enabled(BarState.widget) ? BarState.widget : ""
    signal done()
    function pick(name: string): void {
        if (!DesktopWidgets.enabled(name)) { DesktopWidgets.hidden = false; WidgetPlaces.add(name); BarState.widget = name }
        else if (root.chosen === name) WidgetPlaces.removeCard(name)
        else BarState.widget = name
    }

    Column {
        id: edit
        width: parent.width; spacing: 12
        visible: root.chosen !== ""
        Item {
            width: parent.width; height: 36
            BarText { anchors.verticalCenter: parent.verticalCenter; width: parent.width - 84; elide: Text.ElideRight; text: WidgetRegistry.of(root.chosen).title; font.pixelSize: BarStyle.px(18); font.weight: Font.Bold }
            PanelButton { anchors.right: off.left; anchors.rightMargin: 4; tone: "plain"; icon: "push_pin"; toggled: WidgetPlaces.pinned.includes(root.chosen); tip: toggled ? "Take it out of Tools" : "Also show it in Tools"; onTapped: WidgetPlaces.pin(root.chosen, !toggled) }
            PanelButton { id: off; anchors.right: parent.right; tone: "plain"; icon: "delete"; tip: "Take it off the desktop"; onTapped: WidgetPlaces.removeCard(root.chosen) }
        }
        Row {
            spacing: 16
            // the desktop in small: nine places to put it
            Rectangle {
                width: 156; height: 90; radius: BarStyle.radiusSmall; color: BarStyle.card
                Grid {
                    anchors.centerIn: parent; columns: 3
                    Repeater {
                        model: ["topLeft", "topCenter", "topRight", "centerLeft", "centerCenter", "centerRight", "bottomLeft", "bottomCenter", "bottomRight"]
                        delegate: Item {
                            id: spot
                            required property string modelData
                            readonly property bool here: (Config.options?.desktopWidgets?.[root.chosen]?.anchor ?? "") === modelData
                            width: 50; height: 28
                            Rectangle {
                                anchors.centerIn: parent; width: 40; height: 20; radius: 6
                                color: spot.here ? BarStyle.accent : spotHov.hovered ? BarStyle.hoverFill : "transparent"
                                Rectangle { anchors.centerIn: parent; visible: !spot.here; width: 12; height: 4; radius: 2; color: BarStyle.faint }
                            }
                            HoverHandler { id: spotHov; cursorShape: Qt.PointingHandCursor }
                            TapHandler { gesturePolicy: TapHandler.WithinBounds; onTapped: WidgetPlaces.dock(root.chosen, spot.modelData) }
                        }
                    }
                }
            }
            Column {
                width: root.width - 172; spacing: 8
                BarText { text: "Size"; color: BarStyle.subtext }
                Segments {
                    readonly property real now: WidgetRegistry.scaleOf(root.chosen)
                    items: [{ v: 0.8, t: "S" }, { v: 1, t: "M" }, { v: 1.25, t: "L" }, { v: 1.6, t: "XL" }]
                    value: items.reduce((a, b) => Math.abs(b.v - now) < Math.abs(a.v - now) ? b : a).v
                    onPicked: v => WidgetPlaces.setCardScale(root.chosen, v)
                }
            }
        }
    }
    WidgetShelf {
        id: shelf
        y: edit.visible ? edit.height + 16 : 0
        width: parent.width; height: parent.height - y - 52
        screenRef: root.screenRef; live: root.live; chosen: root.chosen
        onPicked: name => root.pick(name)
        onEscaped: root.done()
    }
    Item {
        y: parent.height - 40; width: parent.width; height: 40
        BarButton { width: freely.width + 28; height: 40; radius: BarStyle.radiusMedium; onTapped: BarState.openBoard()
            Row { id: freely; anchors.centerIn: parent; spacing: 8
                BarIcon { anchors.verticalCenter: parent.verticalCenter; name: "open_with"; size: 18 }
                BarText { anchors.verticalCenter: parent.verticalCenter; text: "Move freely" } } }
        Row {
            anchors { right: parent.right; verticalCenter: parent.verticalCenter } spacing: 2
            PanelButton { tone: "plain"; icon: "undo"; tip: "Undo"; enabled: WidgetPlaces.undoStack.length > 0; opacity: enabled ? 1 : 0.35; onTapped: WidgetPlaces.undo() }
            PanelButton { tone: "plain"; icon: "redo"; tip: "Redo"; enabled: WidgetPlaces.redoStack.length > 0; opacity: enabled ? 1 : 0.35; onTapped: WidgetPlaces.redo() }
            PanelButton { tone: "plain"; icon: "restart_alt"; tip: "All back to their first places"; onTapped: WidgetPlaces.resetAll() }
        }
    }
}
