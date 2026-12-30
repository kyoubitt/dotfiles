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
        function add(name: string): void { root.add(name) }
        function remove(name: string): void { DesktopWidgets.set(name, false) }
        function tidy(): void { root.tidy() }
        function undo(): void { root.undo() }
        function redo(): void { root.redo() }
        function reset(): void { root.resetAll() }
    }

    function cfg(name: string): var { return Config.options?.desktopWidgets?.[name] ?? null }
    // Where a card sits (top-left corner) on a screen of this size, from its anchor and margins.
    function posOf(name: string, W: real, H: real): point {
        const c = root.cfg(name), card = WidgetRegistry.sizeOf(name)
        const a = c?.anchor ?? "topLeft"
        const x = a.endsWith("Right") ? W - card.w - (c?.mx ?? 0) : a.endsWith("Left") ? (c?.mx ?? 0) : (W - card.w) / 2 + (c?.mx ?? 0)
        const y = a.startsWith("bottom") ? H - card.h - (c?.my ?? 0) : a.startsWith("top") ? (c?.my ?? 0) : (H - card.h) / 2 + (c?.my ?? 0)
        return Qt.point(Math.round(x), Math.round(y))
    }
    // ---- Undo / redo / reset: a snapshot of every card's switch and place is kept before each change.
    property var undoStack: []
    property var redoStack: []
    function snapshot(): var {
        const s = {}
        for (const card of WidgetRegistry.cards) {
            const c = root.cfg(card.name)
            if (c) s[card.name] = { enable: c.enable, anchor: c.anchor, mx: c.mx, my: c.my }
        }
        s["__scales"] = [].concat(Config.options?.desktopWidgets?.scales ?? [])
        return s
    }
    function pushUndo(): void { root.undoStack = root.undoStack.concat([root.snapshot()]).slice(-60); root.redoStack = [] }
    function restore(s: var): void {
        if (s["__scales"] && Config.options?.desktopWidgets) Config.options.desktopWidgets.scales = s["__scales"]
        for (const n in s) {
            if (n === "__scales") continue
            const c = root.cfg(n)
            if (!c) continue
            c.anchor = s[n].anchor; c.mx = s[n].mx; c.my = s[n].my
            DesktopWidgets.set(n, s[n].enable)
        }
    }
    function undo(): void {
        if (root.undoStack.length === 0) return
        const last = root.undoStack[root.undoStack.length - 1]
        root.redoStack = root.redoStack.concat([root.snapshot()])
        root.undoStack = root.undoStack.slice(0, -1)
        root.restore(last)
    }
    function redo(): void {
        if (root.redoStack.length === 0) return
        const next = root.redoStack[root.redoStack.length - 1]
        root.undoStack = root.undoStack.concat([root.snapshot()])
        root.redoStack = root.redoStack.slice(0, -1)
        root.restore(next)
    }
    // Every card back to where it sits out of the box (the switches stay as they are). Undo brings the old places back.
    function resetAll(): void {
        root.pushUndo()
        for (const card of WidgetRegistry.cards) {
            const d = WidgetRegistry.defaults[card.name], c = root.cfg(card.name)
            if (d && c) { c.anchor = d.anchor; c.mx = d.mx; c.my = d.my }
        }
        if (Config.options?.desktopWidgets) Config.options.desktopWidgets.scales = []
    }
    function setCardScale(name: string, v: real): void { root.pushUndo(); WidgetRegistry.setScale(name, v) }
    function removeCard(name: string): void { root.pushUndo(); DesktopWidgets.set(name, false) }
    Timer { id: nudgeTimer; interval: 700 }

    function place(name: string, x: real, y: real, W: real, H: real): void { root.pushUndo(); root.placeRaw(name, x, y, W, H) }
    // Writes a top-left position back as the nearest anchor plus margins.
    function placeRaw(name: string, x: real, y: real, W: real, H: real): void {
        const c = root.cfg(name), card = WidgetRegistry.sizeOf(name)
        if (!c) return
        x = Math.round(Math.max(0, Math.min(W - card.w, x)))
        y = Math.round(Math.max(0, Math.min(H - card.h, y)))
        const cx = x + card.w / 2, cy = y + card.h / 2
        const h = cx < W / 3 ? "Left" : cx > 2 * W / 3 ? "Right" : "Center"
        const v = cy < H / 3 ? "top" : cy > 2 * H / 3 ? "bottom" : "center"
        c.anchor = v + h
        c.mx = h === "Left" ? x : h === "Right" ? Math.round(W - x - card.w) : Math.round(x - (W - card.w) / 2)
        c.my = v === "top" ? y : v === "bottom" ? Math.round(H - y - card.h) : Math.round(y - (H - card.h) / 2)
    }
    function add(name: string): void {
        const c = root.cfg(name)
        if (!c) return
        const s = Quickshell.screens[0], card = WidgetRegistry.sizeOf(name)
        const at = WidgetRegistry.snap((s.width - card.w) / 2, (s.height - card.h) / 2, card.w, card.h, s.width, s.height, root.rects(name, s.width, s.height), 0, false, false)
        root.pushUndo()
        DesktopWidgets.set(name, true)
        const f = root.freeSpot(at.x, at.y, card.w, card.h, root.rects(name, s.width, s.height), s.width, s.height)
        root.placeRaw(name, f.x, f.y, s.width, s.height)
    }
    function nudge(name: string, dx: int, dy: int): void {
        const s = Quickshell.screens[0], p = root.posOf(name, s.width, s.height)
        if (!nudgeTimer.running) root.pushUndo()      // one undo step for a run of key presses
        nudgeTimer.restart()
        root.placeRaw(name, p.x + dx, p.y + dy, s.width, s.height)
    }
    // Rectangles of the other enabled cards, for snapping and overlap checks.
    function rects(except: string, W: real, H: real): var {
        const out = []
        for (const card of WidgetRegistry.cards) {
            if (card.name === except || !DesktopWidgets.enabled(card.name)) continue
            const p = root.posOf(card.name, W, H)
            const sz = WidgetRegistry.sizeOf(card.name)
            out.push({ x: p.x, y: p.y, w: sz.w, h: sz.h })
        }
        return out
    }
    // Nearest spot to (x, y) where the card overlaps no other: beside, above or below a neighbour.
    function freeSpot(x: real, y: real, w: real, h: real, others: var, W: real, H: real): point {
        const hit = (cx, cy) => others.some(o => cx < o.x + o.w && cx + w > o.x && cy < o.y + o.h && cy + h > o.y)
        if (!hit(x, y)) return Qt.point(x, y)
        let best = null, bestD = 1e18
        const gap = 8
        for (const o of others) {
            for (const c of [[o.x + o.w + gap, y], [o.x - w - gap, y], [x, o.y + o.h + gap], [x, o.y - h - gap]]) {
                const cx = Math.max(0, Math.min(W - w, c[0])), cy = Math.max(0, Math.min(H - h, c[1]))
                if (hit(cx, cy)) continue
                const d = (cx - x) * (cx - x) + (cy - y) * (cy - y)
                if (d < bestD) { bestD = d; best = Qt.point(cx, cy) }
            }
        }
        return best ?? Qt.point(x, y)
    }
    // Packs the enabled cards left to right, top to bottom.
    function tidy(): void {
        const s = Quickshell.screens[0]
        const g = 8
        root.pushUndo()
        let x = Math.ceil(60 / g) * g, y = Math.ceil(110 / g) * g, rowH = 0
        for (const card of WidgetRegistry.cards) {
            if (!DesktopWidgets.enabled(card.name)) continue
            const sz = WidgetRegistry.sizeOf(card.name)
            if (x + sz.w > s.width - 60) { x = Math.ceil(60 / g) * g; y += Math.ceil((rowH + 16) / g) * g; rowH = 0 }
            root.placeRaw(card.name, x, y, s.width, s.height)
            x += Math.ceil((sz.w + 16) / g) * g; rowH = Math.max(rowH, sz.h)
        }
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
                        if (event.modifiers & Qt.ShiftModifier) root.redo(); else root.undo()
                        event.accepted = true; return
                    }
                    if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_Y) { root.redo(); event.accepted = true; return }
                    const step = (event.modifiers & Qt.ShiftModifier) ? 1 : 8
                    if (win.selected === "") return
                    if (event.key === Qt.Key_Left) root.nudge(win.selected, -step, 0)
                    else if (event.key === Qt.Key_Right) root.nudge(win.selected, step, 0)
                    else if (event.key === Qt.Key_Up) root.nudge(win.selected, 0, -step)
                    else if (event.key === Qt.Key_Down) root.nudge(win.selected, 0, step)
                    else if (event.key === Qt.Key_Delete) { root.removeCard(win.selected); win.selected = "" }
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
                    readonly property point home: root.posOf(modelData.name, win.width, win.height)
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
                                root.rects(frame.modelData.name, win.width, win.height), 0, false, (mouse.modifiers & Qt.AltModifier) !== 0)
                            frame.x = to.x; frame.y = to.y
                            win.guideX = to.gx; win.guideY = to.gy
                        }
                        onReleased: {
                            win.guideX = -1; win.guideY = -1
                            if (!frame.dragging) return
                            const f = root.freeSpot(frame.x, frame.y, frame.width, frame.height, root.rects(frame.modelData.name, win.width, win.height), win.width, win.height)
                            frame.target = f
                            root.place(frame.modelData.name, f.x, f.y, win.width, win.height)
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
                        TapHandler { gesturePolicy: TapHandler.WithinBounds; onTapped: { win.selected = ""; root.removeCard(frame.modelData.name) } }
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
                            onPressed: mouse => { root.pushUndo(); grip.startScale = WidgetRegistry.scaleOf(frame.modelData.name); grip.startW = Math.max(1, frame.width); grip.startX = mapToItem(win.contentItem, mouse.x, 0).x; win.selected = frame.modelData.name }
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
                Rectangle {
                    id: searchBox
                    x: 20; y: 64; width: parent.width - 40; height: 42; radius: BarStyle.radiusMedium; color: BarStyle.card
                    BarIcon { x: 14; anchors.verticalCenter: parent.verticalCenter; name: "search"; size: 18; color: BarStyle.subtext }
                    BarText { x: 42; anchors.verticalCenter: parent.verticalCenter; visible: search.text === ""; text: "Search widgets"; color: BarStyle.subtext }
                    TextInput {
                        id: search
                        x: 42; width: parent.width - 60; height: parent.height; verticalAlignment: TextInput.AlignVCenter
                        color: BarStyle.text; font.family: BarStyle.displayFont; font.pixelSize: BarStyle.fontSize; clip: true
                        selectionColor: BarStyle.accent; selectedTextColor: BarStyle.inkOnAccent
                        Connections { target: win; function onPickerOpenChanged(): void { search.text = ""; if (win.pickerOpen) search.forceActiveFocus(); else keys.forceActiveFocus() } }
                        Keys.onEscapePressed: win.pickerOpen = false
                    }
                }
                Flickable {
                    id: shelf
                    x: 20; y: 120; width: parent.width - 40; height: parent.height - y - 16; clip: true
                    contentHeight: rows.height; boundsBehavior: Flickable.StopAtBounds
                    readonly property var found: {
                        const q = search.text.trim().toLowerCase()
                        return WidgetRegistry.cards.filter(c => q === "" || c.title.toLowerCase().includes(q) || c.cat.toLowerCase().includes(q))
                    }
                    BarText { visible: shelf.found.length === 0; width: parent.width; topPadding: 24; horizontalAlignment: Text.AlignHCenter; text: "No widget is called that"; color: BarStyle.subtext }
                    Column {
                        id: rows
                        width: parent.width; spacing: 14
                        Repeater {
                            model: win.pickerOpen || picker.visible ? ["Clocks", "Info", "Media", "Tools", "Fun"].filter(c => shelf.found.some(f => f.cat === c)) : []
                            delegate: Column {
                                id: kind
                                required property string modelData
                                width: rows.width; spacing: 6
                                BarText { text: kind.modelData; font.weight: Font.Bold; color: BarStyle.subtext }
                                Flow {
                                    width: parent.width; spacing: 8
                                    Repeater {
                                        model: shelf.found.filter(f => f.cat === kind.modelData)
                                        delegate: BarButton {
                                            id: tile
                                            required property var modelData
                                            readonly property bool added: DesktopWidgets.enabled(modelData.name)
                                            // only what is in sight is drawn
                                            readonly property bool seen: { void shelf.contentY; void rows.height; const t = tile.mapToItem(rows, 0, 0).y - shelf.contentY; return t < shelf.height + 120 && t + height > -120 }
                                            width: (rows.width - 8) / 2; height: 146; radius: BarStyle.radiusMedium
                                            onTapped: { if (tile.added) root.removeCard(tile.modelData.name); else { root.add(tile.modelData.name); win.selected = tile.modelData.name; keys.forceActiveFocus() } }
                                            Item {
                                                id: stage
                                                x: 10; y: 10; width: parent.width - 20; height: 96
                                                Loader {
                                                    id: mini
                                                    active: tile.seen
                                                    anchors.centerIn: parent
                                                    scale: Math.min(1, stage.width / Math.max(1, width), stage.height / Math.max(1, height))
                                                    sourceComponent: Component { CardView { name: tile.modelData.name; screenRef: win.screen; enabled: false } }
                                                }
                                            }
                                            Rectangle {
                                                anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 7 }
                                                width: label.implicitWidth + 20; height: 26; radius: BarStyle.radiusSmall; color: tile.added ? BarStyle.accent : "transparent"
                                                BarText { id: label; anchors.centerIn: parent; text: tile.modelData.title; color: tile.added ? BarStyle.inkOnAccent : BarStyle.text; font.weight: tile.added ? Font.Bold : Font.Medium }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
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
                    BarButton { tone: "plain"; width: tidyText.implicitWidth + 28; height: 40; radius: BarStyle.radiusMedium; onTapped: root.tidy(); BarText { id: tidyText; anchors.centerIn: parent; text: "Tidy up" } }
                    EditorTools {
                        canUndo: root.undoStack.length > 0; canRedo: root.redoStack.length > 0
                        onUndo: root.undo(); onRedo: root.redo(); onReset: root.resetAll(); onDone: BarState.board = false
                    }
                }
            }
        }
    }
}
