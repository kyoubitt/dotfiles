pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs
import qs.services
import qs.modules.common
import qs.modules.desktopWidgets

// The widget editor: your desktop without its windows, and the real cards on it. Drag one anywhere; it holds on to the edges
// and the other cards when they line up. Its place is saved as a corner and two margins. New cards wait behind Add.
Scope {
    id: root

    IpcHandler {
        target: "widgetboard"
        function toggle(): void { BarState.toggleBoard() }
        function open(): void { BarState.openBoard() }
        function close(): void { BarState.board = false }
        function add(name: string): void { WidgetPlaces.add(name) }
        function remove(name: string): void { DesktopWidgets.set(name, false) }
        function tidy(): void { WidgetPlaces.tidy() }
        function undo(): void { WidgetPlaces.undo() }
        function redo(): void { WidgetPlaces.redo() }
        function reset(): void { WidgetPlaces.resetAll() }
    }

    Variants {
        model: BarState.board ? Quickshell.screens : []

        PanelWindow {
            id: win
            required property var modelData
            property string selected: ""
            property bool pickerOpen: false
            property real guideX: -1
            property real guideY: -1
            // the picture behind the cards, for their glass
            readonly property Item wallpaperLayer: back.picture

            screen: modelData
            visible: BarState.board && !NiriService.inOverview
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            anchors { left: true; right: true; top: true; bottom: true }
            WlrLayershell.namespace: "quickshell:umbra-widget-board"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand
            onVisibleChanged: if (!visible) { selected = ""; pickerOpen = false }

            // the strip with the bar stays open: the real bar shows through
            EditorBack {
                id: back
                from: BarStyle.barHeight
                GlassSheet { edge: "bottom"; x: tools.x; y: tools.y; width: tools.width; height: tools.height; color: "#ffffff" }
                GlassSheet { edge: "right"; x: picker.x; y: picker.y; width: picker.width; height: picker.height; color: "#ffffff" }
            }
            Item {
                id: keys
                anchors.fill: parent
                focus: true
                Keys.onEscapePressed: { if (win.pickerOpen) win.pickerOpen = false; else if (win.selected !== "") win.selected = ""; else BarState.board = false }
                Keys.onPressed: event => {
                    if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_Z) {
                        if (event.modifiers & Qt.ShiftModifier) WidgetPlaces.redo(); else WidgetPlaces.undo()
                        event.accepted = true; return
                    }
                    if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_Y) { WidgetPlaces.redo(); event.accepted = true; return }
                    const step = (event.modifiers & Qt.ShiftModifier) ? 1 : 8
                    if (win.selected === "") return
                    if (event.key === Qt.Key_Left) WidgetPlaces.nudge(win.selected, -step, 0)
                    else if (event.key === Qt.Key_Right) WidgetPlaces.nudge(win.selected, step, 0)
                    else if (event.key === Qt.Key_Up) WidgetPlaces.nudge(win.selected, 0, -step)
                    else if (event.key === Qt.Key_Down) WidgetPlaces.nudge(win.selected, 0, step)
                    else if (event.key === Qt.Key_Delete) { WidgetPlaces.removeCard(win.selected); win.selected = "" }
                    else return
                    event.accepted = true
                }
                MouseArea { anchors.fill: parent; onClicked: { win.selected = ""; win.pickerOpen = false } }
            }
            // only while something lines up: with an edge or the middle of the screen, or with another card
            Rectangle { visible: win.guideX >= 0; x: Math.min(win.width - 2, win.guideX - 1); width: 2; height: parent.height; color: BarStyle.accent; opacity: 0.8 }
            Rectangle { visible: win.guideY >= 0; y: Math.min(win.height - 2, win.guideY - 1); height: 2; width: parent.width; color: BarStyle.accent; opacity: 0.8 }

            Repeater {
                model: WidgetRegistry.cards.filter(c => DesktopWidgets.enabled(c.name))
                delegate: Item {
                    id: frame
                    required property var modelData
                    readonly property point home: WidgetPlaces.posOf(modelData.name, win.width, win.height)
                    // `home` is put together from three settings and passes through wrong values while they are written;
                    // `target` only takes it once they settle.
                    property point target: Qt.point(0, 0)
                    onHomeChanged: settle.restart()
                    Component.onCompleted: { target = home; Qt.callLater(() => frame.placed = true) }
                    Timer { id: settle; interval: 24; onTriggered: frame.target = frame.home }
                    readonly property bool selected: win.selected === modelData.name
                    readonly property bool near: selected || dragging || dragHover.hovered
                    property bool placed: false
                    property bool dragging: false
                    property real grabX: 0
                    property real grabY: 0
                    readonly property var size: WidgetRegistry.sizeOf(modelData.name)
                    width: size.w; height: size.h
                    Binding on x { when: !frame.dragging; value: frame.target.x }
                    Binding on y { when: !frame.dragging; value: frame.target.y }
                    Behavior on x { enabled: frame.placed && !frame.dragging; NumberAnimation { duration: BarStyle.ms(180); easing.type: Easing.OutCubic } }
                    Behavior on y { enabled: frame.placed && !frame.dragging; NumberAnimation { duration: BarStyle.ms(180); easing.type: Easing.OutCubic } }
                    z: dragging ? 10 : (selected ? 5 : 1)
                    // out of the way of the list of widgets
                    opacity: win.pickerOpen && x + width > win.width - picker.width ? 0 : 1
                    visible: opacity > 0
                    Behavior on opacity { NumberAnimation { duration: BarStyle.ms(140) } }
                    // the chosen one lies on a soft shadow
                    RectangularShadow { anchors.fill: parent; visible: frame.selected || frame.dragging; radius: BarStyle.radiusLarge; blur: frame.dragging ? 40 : 24; offset.y: frame.dragging ? 14 : 6; color: Qt.rgba(0, 0, 0, 0.45) }

                    // The card itself, live; input is the board's, not the card's.
                    CardView {
                        id: live
                        name: frame.modelData.name
                        screenRef: win.screen
                        enabled: false
                        readonly property real cs: WidgetRegistry.visualScale(frame.modelData.name)
                        scale: cs
                        transformOrigin: Item.TopLeft
                        onCsChanged: WidgetRegistry.report(frame.modelData.name, live.width * cs, live.height * cs)
                        onLoaded: WidgetRegistry.report(frame.modelData.name, live.width * cs, live.height * cs)
                        onWidthChanged: WidgetRegistry.report(frame.modelData.name, live.width * cs, live.height * cs)
                        onHeightChanged: WidgetRegistry.report(frame.modelData.name, live.width * cs, live.height * cs)
                    }
                    HoverHandler { id: dragHover }
                    MouseArea {
                        id: dragArea
                        anchors.fill: parent
                        cursorShape: frame.dragging ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                        property point from
                        onPressed: mouse => {
                            keys.forceActiveFocus()
                            win.selected = frame.modelData.name
                            from = mapToItem(win.contentItem, mouse.x, mouse.y)
                            frame.grabX = mouse.x; frame.grabY = mouse.y
                        }
                        onPositionChanged: mouse => {
                            const p = mapToItem(win.contentItem, mouse.x, mouse.y)
                            if (!frame.dragging && Math.hypot(p.x - from.x, p.y - from.y) < 5) return
                            frame.dragging = true
                            const to = WidgetRegistry.snap(p.x - frame.grabX, p.y - frame.grabY, frame.width, frame.height, win.width, win.height,
                                WidgetPlaces.rects(frame.modelData.name, win.width, win.height), 0, false, (mouse.modifiers & Qt.AltModifier) !== 0)
                            frame.x = to.x; frame.y = to.y
                            win.guideX = to.gx; win.guideY = to.gy
                        }
                        onReleased: {
                            win.guideX = -1; win.guideY = -1
                            if (!frame.dragging) return
                            const f = WidgetPlaces.freeSpot(frame.x, frame.y, frame.width, frame.height, WidgetPlaces.rects(frame.modelData.name, win.width, win.height), win.width, win.height)
                            frame.target = f
                            WidgetPlaces.place(frame.modelData.name, f.x, f.y, win.width, win.height)
                            frame.dragging = false
                        }
                        onCanceled: { frame.dragging = false; win.guideX = -1; win.guideY = -1 }
                    }
                    // its name, and what can be done with it: off the desktop, and larger or smaller by the corner
                    Rectangle {
                        visible: frame.near && !frame.dragging
                        x: 0; y: frame.y > BarStyle.barHeight + height + 8 ? -height - 6 : parent.height + 6
                        height: 28; width: tagText.implicitWidth + 24; radius: BarStyle.radiusSmall
                        color: frame.selected ? BarStyle.accent : BarStyle.surface
                        BarText { id: tagText; anchors.centerIn: parent; text: frame.modelData.title + (grab.pressed ? "  " + Math.round(WidgetRegistry.scaleOf(frame.modelData.name) * 100) + "%" : ""); font.weight: frame.selected ? Font.Bold : Font.Medium; color: frame.selected ? BarStyle.inkOnAccent : BarStyle.text }
                    }
                    Rectangle {
                        visible: frame.near && !frame.dragging && !grab.pressed
                        anchors { top: parent.top; right: parent.right; margins: 6 }
                        width: 30; height: 30; radius: BarStyle.radiusSmall; color: offHov.hovered ? BarStyle.danger : BarStyle.surface
                        BarIcon { anchors.centerIn: parent; name: "close"; size: 16; color: offHov.hovered ? "#ffffff" : BarStyle.text }
                        HoverHandler { id: offHov; cursorShape: Qt.PointingHandCursor }
                        TapHandler { gesturePolicy: TapHandler.WithinBounds; onTapped: { win.selected = ""; WidgetPlaces.removeCard(frame.modelData.name) } }
                    }
                    Rectangle {
                        id: grip
                        visible: frame.near && !frame.dragging
                        anchors { right: parent.right; bottom: parent.bottom; margins: 6 }
                        width: 30; height: 30; radius: BarStyle.radiusSmall; color: grab.pressed || grab.containsMouse ? BarStyle.accent : BarStyle.surface
                        BarIcon { anchors.centerIn: parent; name: "open_in_full"; size: 15; rotation: 90; color: grab.pressed || grab.containsMouse ? BarStyle.inkOnAccent : BarStyle.text }
                        property real startScale: 1
                        property real startW: 1
                        property real startX: 0
                        MouseArea {
                            id: grab
                            anchors { fill: parent; margins: -6 }
                            hoverEnabled: true; preventStealing: true; cursorShape: Qt.SizeFDiagCursor
                            onPressed: mouse => { WidgetPlaces.pushUndo(); grip.startScale = WidgetRegistry.scaleOf(frame.modelData.name); grip.startW = Math.max(1, frame.width); grip.startX = mapToItem(win.contentItem, mouse.x, 0).x; win.selected = frame.modelData.name }
                            onPositionChanged: mouse => {
                                if (!pressed) return
                                const dx = mapToItem(win.contentItem, mouse.x, 0).x - grip.startX
                                const k = Math.max(0.6, Math.min(1.8, grip.startScale * (grip.startW + dx) / grip.startW))
                                WidgetRegistry.setScale(frame.modelData.name, Math.round(k * 20) / 20)
                            }
                        }
                    }
                }
            }

            // ---- every card there is, small and real. A click puts it on the desktop or takes it off
            GlassSheet {
                id: picker
                edge: "right"
                property real open: win.pickerOpen ? 1 : 0
                Behavior on open { NumberAnimation { duration: BarStyle.ms(200); easing.type: Easing.OutCubic } }
                visible: open > 0
                width: 452; height: Math.min(win.height - BarStyle.barHeight - 120, 860)
                x: win.width - width * open; y: Math.round((win.height + BarStyle.barHeight - height) / 2)
                z: 30
                MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onWheel: w => w.accepted = true }
                BarText { x: 24; y: 20; text: "Widgets"; font.pixelSize: BarStyle.px(22); font.weight: Font.Bold }
                PanelButton { anchors { right: parent.right; rightMargin: 20 } y: 16; tone: "plain"; icon: "close"; tip: "Close"; onTapped: win.pickerOpen = false }
                WidgetShelf {
                    id: shelf
                    x: 20; y: 64; width: parent.width - 40; height: parent.height - y - 16
                    screenRef: win.screen; live: win.pickerOpen || picker.visible
                    Connections { target: win; function onPickerOpenChanged(): void { shelf.clear(); if (win.pickerOpen) shelf.focusSearch(); else keys.forceActiveFocus() } }
                    onEscaped: win.pickerOpen = false
                    onPicked: name => { if (DesktopWidgets.enabled(name)) WidgetPlaces.removeCard(name); else { WidgetPlaces.add(name); win.selected = name; keys.forceActiveFocus() } }
                }
            }

            // ---- the buttons, on a sheet at the lower edge like the dock
            GlassSheet {
                id: tools
                edge: "bottom"
                width: buttons.width + 32; height: 64
                x: Math.round((win.width - width) / 2); y: win.height - height
                z: 20
                MouseArea { anchors.fill: parent }
                Row {
                    id: buttons
                    x: 16; y: 12; spacing: 4
                    BarButton { id: addBtn; tone: "tonal"; toggled: win.pickerOpen; width: addRow.width + 28; height: 40; radius: BarStyle.radiusMedium; onTapped: win.pickerOpen = !win.pickerOpen
                        Row { id: addRow; anchors.centerIn: parent; spacing: 8; BarIcon { name: "add"; size: 20; color: addBtn.ink; anchors.verticalCenter: parent.verticalCenter } BarText { text: "Add"; color: addBtn.ink; anchors.verticalCenter: parent.verticalCenter } } }
                    BarButton { tone: "plain"; width: tidyText.implicitWidth + 28; height: 40; radius: BarStyle.radiusMedium; onTapped: WidgetPlaces.tidy(); BarText { id: tidyText; anchors.centerIn: parent; text: "Tidy up" } }
                    EditorTools {
                        canUndo: WidgetPlaces.undoStack.length > 0; canRedo: WidgetPlaces.redoStack.length > 0
                        onUndo: WidgetPlaces.undo(); onRedo: WidgetPlaces.redo(); onReset: WidgetPlaces.resetAll(); onDone: BarState.board = false
                    }
                }
            }
        }
    }
}
