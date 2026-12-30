pragma ComponentBehavior: Bound

import QtQuick
import QtQml.Models
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs
import qs.services
import qs.modules.common

// The bar editor: your real bar at the top, under it a shelf with the blocks that are not on it. Pick a block up and the
// others slide aside where it will land; put it down on the shelf to take it off. A click chooses a block for the arrow keys.
Scope {
    id: root

    property bool open: false
    // Settings is closed while the editor is up, so the two never stack.
    onOpenChanged: { BarState.editingBar = open; if (open) GlobalStates.settingsOpen = false }

    IpcHandler {
        target: "baredit"
        function open(): void { BarState.closeAll(); root.open = true }
        function close(): void { root.open = false }
        function toggle(): void { if (root.open) root.open = false; else { BarState.closeAll(); root.open = true } }
        function reset(): void { root.resetAll() }
        function undo(): void { root.undo() }
        function redo(): void { root.redo() }
        // the drag by hand (screen x, y), for testing without a pointer: press, move, release
        function press(x: int, y: int): void { root.win0()?.beginDrag(x, y) }
        function move(x: int, y: int): void { root.win0()?.moveDrag(x, y) }
        function release(): void { root.win0()?.endDrag() }
        function layout(): string { return JSON.stringify(root.layout) }
        function state(): string { return JSON.stringify({ open: root.open, overview: NiriService.inOverview, win: root.win0() ? root.win0().visible : null, editing: BarState.editingBar }) }
    }
    function win0(): var { return variants.instances[0] ?? null }

    readonly property var info: ({
        left: { t: "Menu", i: "menu" },
        workspaces: { t: "Workspaces", i: "grid_view" },
        media: { t: "Music", i: "music_note" },
        timedate: { t: "Clock and date", i: "schedule" },
        sysmon: { t: "System monitor", i: "monitoring" },
        cpuram: { t: "CPU and memory", i: "memory" },
        info: { t: "Indicators", i: "keyboard_capslock" },
        tray: { t: "Tray", i: "apps" },
        dnd: { t: "Do not disturb", i: "notifications" },
        clip: { t: "Clipboard", i: "content_paste" },
        wifi: { t: "Network", i: "wifi" },
        bt: { t: "Bluetooth", i: "bluetooth" },
        vol: { t: "Volume", i: "volume_up" },
        bat: { t: "Battery", i: "battery_full" },
        focus: { t: "Window title", i: "web_asset" },
        vis: { t: "Visualizer", i: "equalizer" }
    })
    // Out of the box. Reset puts exactly this back.
    readonly property var defaults: ({
        left: ["left", "media", "workspaces"], middle: ["timedate"],
        right: ["sysmon", "cpuram", "info", "tray", "dnd", "clip", "wifi", "bt", "vol", "bat"], hidden: ["focus", "vis"]
    })

    readonly property var top: Config.options?.bars?.top ?? ({})
    // What is in each box now; a block that is in none of them goes back to its default box.
    readonly property var layout: {
        const l = { left: [].concat(top.layoutLeft ?? []), middle: [].concat(top.layoutMiddle ?? []), right: [].concat(top.layoutRight ?? []), hidden: [].concat(top.layoutHidden ?? []) }
        const seen = {}
        for (const k in l) for (const id of l[k]) seen[id] = true
        for (const k in root.defaults) for (const id of root.defaults[k]) if (!seen[id]) l[k === "hidden" ? "right" : k].push(id)
        for (const k in l) l[k] = l[k].filter(id => id in root.info)
        return l
    }
    function setLayout(l: var): void {
        const t = Config.options?.bars?.top
        if (!t) return
        t.layoutLeft = l.left; t.layoutMiddle = l.middle; t.layoutRight = l.right; t.layoutHidden = l.hidden
    }
    // one click: take a block off the bar (into Hidden) or put it back in its usual box
    function isHidden(id: string): bool { return root.layout.hidden.includes(id) }
    function toggleBlock(id: string): void {
        root.pushUndo()
        const l = { left: root.layout.left.filter(x => x !== id), middle: root.layout.middle.filter(x => x !== id), right: root.layout.right.filter(x => x !== id), hidden: root.layout.hidden.filter(x => x !== id) }
        if (!root.isHidden(id)) l.hidden.push(id)
        else {
            let to = "right"
            for (const k of ["left", "middle", "right"]) if (root.defaults[k].includes(id)) to = k
            l[to].push(id)
        }
        root.setLayout(l)
    }
    function copy(): var { const l = root.layout; return { left: l.left.slice(), middle: l.middle.slice(), right: l.right.slice(), hidden: l.hidden.slice() } }
    function zoneOf(id: string): string { return ["left", "middle", "right", "hidden"].find(k => root.layout[k].includes(id)) ?? "" }
    // the arrow keys: one place along the bar, at the end of a group on into the next one
    function step(id: string, by: int): void {
        const l = root.copy(), k = root.zoneOf(id), order = ["left", "middle", "right"], z = order.indexOf(k)
        if (z < 0) return
        const at = l[k].indexOf(id), to = at + by
        if ((to < 0 || to >= l[k].length) && !order[z + by]) return
        root.pushUndo(); l[k].splice(at, 1)
        if (to >= 0 && to <= l[k].length) l[k].splice(to, 0, id)
        else if (by > 0) l[order[z + 1]].unshift(id)
        else l[order[z - 1]].push(id)
        root.setLayout(l)
    }

    // ---- history
    property var undoStack: []
    property var redoStack: []
    function snapshot(): var { return root.copy() }
    function restore(s: var): void { root.setLayout(s) }
    function pushUndo(): void { root.undoStack = root.undoStack.concat([root.snapshot()]).slice(-60); root.redoStack = [] }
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
    function resetAll(): void {
        root.pushUndo()
        root.setLayout({ left: root.defaults.left.slice(), middle: root.defaults.middle.slice(), right: root.defaults.right.slice(), hidden: root.defaults.hidden.slice() })
    }

    Variants {
        id: variants
        model: root.open ? Quickshell.screens : []

        PanelWindow {
            id: win
            required property var modelData

            // what is held: its id, which group it came from, where the pointer is, and where it will land
            property string dragId: ""
            property string dragFrom: ""
            property var drop: ({ zone: "", index: 0 })
            property real px: 0
            property real py: 0
            property real grabX: 0
            property real grabY: 0
            property real heldW: 0
            property Item dragItem: null
            // pressed but not moved yet: a click, not a drag
            property string pressId: ""
            property point pressAt: Qt.point(0, 0)
            property string chosen: ""

            screen: modelData
            visible: root.open && !NiriService.inOverview
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            anchors { left: true; right: true; top: true; bottom: true }
            WlrLayershell.namespace: "quickshell:umbra-bar-editor"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand
            onVisibleChanged: if (!visible) { win.cancelDrag(); win.chosen = "" }

            readonly property int barH: BarStyle.barHeight
            readonly property int sidePad: 6

            function repOf(key: string): Repeater { return key === "left" ? leftRow.rep : key === "middle" ? midRow.rep : key === "right" ? rightRow.rep : hiddenRep }
            function cancelDrag(): void { win.dragItem = null; win.dragId = ""; win.dragFrom = ""; win.pressId = "" }
            function at(x: real, y: real): var {
                for (const k of ["left", "middle", "right", "hidden"]) {
                    const rep = win.repOf(k)
                    for (let j = 0; j < rep.count; j++) {
                        const it = rep.itemAt(j), p = it?.mapToItem(canvas, 0, 0)
                        if (it && x >= p.x && x <= p.x + it.width && y >= p.y && y <= p.y + it.height) return { zone: k, item: it, id: root.layout[k][j] }
                    }
                }
                return null
            }
            function beginDrag(x: real, y: real): void {
                const hit = win.at(x, y)
                win.pressId = hit?.id ?? ""; win.pressAt = Qt.point(x, y)
                if (!hit) win.chosen = ""
            }
            function lift(): void {
                const hit = win.at(win.pressAt.x, win.pressAt.y)
                win.pressId = ""
                if (!hit) return
                const p = hit.item.face.mapToItem(canvas, 0, 0)
                win.grabX = win.pressAt.x - p.x; win.grabY = win.pressAt.y - p.y; win.heldW = hit.item.face.width
                win.dragItem = hit.item.face; win.dragFrom = hit.zone; win.chosen = ""
                win.drop = { zone: hit.zone, index: root.layout[hit.zone].indexOf(hit.id) }
                win.dragId = hit.id
            }
            // The groups as they would lie with no gap open: where each starts, and how wide its blocks are. Measuring these and
            // not the moving blocks keeps the gap from jumping back and forth.
            function lie(key: string): var {
                const rep = win.repOf(key), w = []
                for (let j = 0; j < rep.count; j++) if (root.layout[key][j] !== win.dragId) w.push(rep.itemAt(j)?.own ?? 0)
                const all = w.reduce((a, b) => a + b, 0) + win.heldW
                return { w: w, start: key === "left" ? win.sidePad : key === "right" ? win.width - win.sidePad - all : (win.width - all) / 2, all: all }
            }
            function moveDrag(x: real, y: real): void {
                if (win.pressId !== "" && Math.hypot(x - win.pressAt.x, y - win.pressAt.y) > 6) win.lift()
                if (win.dragId === "") return
                win.px = x; win.py = y
                let zone = "hidden", index = root.layout.hidden.filter(i => i !== win.dragId).length
                if (y < win.barH + 44) {
                    const mid = x - win.grabX + win.heldW / 2
                    let best = 1e9, lie = null
                    for (const k of ["left", "middle", "right"]) {
                        const l = win.lie(k), far = Math.max(l.start - mid, mid - l.start - l.all, 0)
                        if (far < best) { best = far; zone = k; lie = l }
                    }
                    index = 0
                    for (let at = lie.start; index < lie.w.length && mid > at + (lie.w[index] + win.heldW) / 2; index++) at += lie.w[index]
                }
                if (win.drop.zone !== zone || win.drop.index !== index) win.drop = { zone: zone, index: index }
            }
            function endDrag(): void {
                if (win.pressId !== "") {      // a click: on the shelf it puts the block back, on the bar it chooses it
                    const id = win.pressId
                    win.pressId = ""
                    if (root.isHidden(id)) root.toggleBlock(id)
                    win.chosen = id
                    return
                }
                if (win.dragId === "") return
                const l = root.copy(), id = win.dragId, to = win.drop, from = win.dragFrom, was = l[from].indexOf(id)
                l[from].splice(was, 1)
                l[to.zone].splice(Math.min(to.index, l[to.zone].length), 0, id)
                win.cancelDrag()
                if (to.zone === from && to.index === was) return
                root.pushUndo(); root.setLayout(l)
                if (to.zone !== "hidden") win.chosen = id
            }

            // one block, with the gap that opens before it
            component Slot: Item {
                id: slot
                required property string modelData
                required property int index
                property string zone: ""
                readonly property alias face: piece
                readonly property real own: piece.width
                readonly property bool held: win.dragId === modelData
                readonly property int place: index - (win.dragFrom === zone && root.layout[zone].indexOf(win.dragId) < index ? 1 : 0)
                readonly property bool gap: win.dragId !== "" && !held && win.drop.zone === zone && win.drop.index === place
                width: (held ? 0 : own) + (gap ? win.heldW : 0); height: win.barH
                Behavior on width { enabled: win.dragId !== ""; NumberAnimation { duration: BarStyle.ms(150); easing.type: Easing.OutCubic } }
                Rectangle { visible: win.chosen === slot.modelData; x: parent.width - piece.width + 1; y: 3; width: piece.width - 2; height: parent.height - 6; radius: BarStyle.radiusSmall; color: BarStyle.accentContainer }
                Item { width: piece.width; height: parent.height; x: slot.held ? 0 : parent.width - width; opacity: slot.held ? 0 : 1; Piece { id: piece; blockId: slot.modelData } }
            }
            // the block itself; one that has nothing to show right now is its icon
            component Piece: Item {
                id: pc
                property string blockId: ""
                readonly property bool empty: !real.visible || real.width < 4 || (blockId === "vis" && !MprisController.isPlaying)
                width: empty ? 34 : real.width; height: win.barH
                BarBlock { id: real; opacity: pc.empty ? 0 : 1; blockId: pc.blockId; barHeight: win.barH; screen: win.modelData; enabled: false }
                BarIcon { visible: pc.empty; anchors.centerIn: parent; name: root.info[pc.blockId]?.i ?? "widgets"; size: 18; color: BarStyle.faint }
            }

            Item {
                id: canvas
                anchors.fill: parent
                focus: true
                Keys.onEscapePressed: if (win.chosen !== "") win.chosen = ""; else root.open = false
                Keys.onPressed: event => {
                    event.accepted = true
                    if (event.modifiers & Qt.ControlModifier) {
                        if (event.key === Qt.Key_Y || (event.key === Qt.Key_Z && (event.modifiers & Qt.ShiftModifier))) root.redo()
                        else if (event.key === Qt.Key_Z) root.undo()
                    } else if (win.chosen === "") {
                        if (event.key === Qt.Key_Left || event.key === Qt.Key_Right) win.chosen = [...root.layout.left, ...root.layout.middle, ...root.layout.right].at(event.key === Qt.Key_Left ? -1 : 0) ?? ""
                        else event.accepted = false
                    } else if (event.key === Qt.Key_Left) root.step(win.chosen, -1)
                    else if (event.key === Qt.Key_Right) root.step(win.chosen, 1)
                    else if ([Qt.Key_Down, Qt.Key_Delete].includes(event.key)) { if (!root.isHidden(win.chosen)) root.toggleBlock(win.chosen) }
                    else if (event.key === Qt.Key_Up) { if (root.isHidden(win.chosen)) root.toggleBlock(win.chosen) }
                    else event.accepted = false
                }

                EditorBack {
                    GlassSheet { visible: BarStyle.frosted; width: leftSheet.width; height: win.barH; cornerStart: true; color: "#ffffff" }
                    GlassSheet { visible: BarStyle.frosted; x: midSheet.x; width: midSheet.width; height: win.barH; color: "#ffffff" }
                    GlassSheet { visible: BarStyle.frosted; x: rightSheet.x; width: rightSheet.width; height: win.barH; cornerEnd: true; color: "#ffffff" }
                    Rectangle { x: panel.x; y: panel.y; width: panel.width; height: panel.height; radius: panel.radius }
                }

                // ---- the bar as it will look; its blocks are the real ones, only the clicks are the editor's
                GlassSheet { id: leftSheet; width: leftRow.width + 12; height: win.barH; cornerStart: true; color: BarStyle.glassClear }
                GlassSheet { id: midSheet; x: midRow.x - 6; width: midRow.width + 12; height: win.barH; color: BarStyle.glassClear }
                GlassSheet { id: rightSheet; x: parent.width - width; width: rightRow.width + 12; height: win.barH; cornerEnd: true; color: BarStyle.glassClear }
                component Group: Row {
                    id: group
                    property string zone: ""
                    property alias rep: slots
                    height: win.barH
                    Repeater { id: slots; model: root.layout[group.zone]; delegate: Slot { zone: group.zone } }
                    // the gap after the last one
                    Item {
                        height: 1; width: win.dragId !== "" && win.drop.zone === group.zone && win.drop.index >= root.layout[group.zone].filter(i => i !== win.dragId).length ? win.heldW : root.layout[group.zone].length === 0 ? 60 : 0
                        Behavior on width { enabled: win.dragId !== ""; NumberAnimation { duration: BarStyle.ms(150); easing.type: Easing.OutCubic } }
                    }
                }
                Group { id: leftRow; zone: "left"; x: win.sidePad }
                Group { id: midRow; zone: "middle"; x: Math.max(leftRow.x + leftRow.width + 48, Math.min(Math.round((parent.width - width) / 2), rightRow.x - width - 48)) }
                Group { id: rightRow; zone: "right"; x: parent.width - width - win.sidePad }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: win.dragId !== "" ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                    onPressed: m => { canvas.forceActiveFocus(); win.beginDrag(m.x, m.y) }
                    onPositionChanged: m => win.moveDrag(m.x, m.y)
                    onReleased: win.endDrag()
                    onCanceled: win.cancelDrag()
                }

                // ---- the panel: what to do, the shelf, and the four buttons
                GlassPane {
                    id: panel
                    readonly property bool target: win.dragId !== "" && win.drop.zone === "hidden"
                    width: Math.min(780, win.width - 48); height: shelf.y + shelf.height + 20
                    x: Math.round((win.width - width) / 2); y: win.barH + 96
                    radius: BarStyle.radiusSheet
                    Column {
                        x: 24; y: 18; spacing: 2; width: parent.width - tools.width - 64
                        BarText { text: win.chosen !== "" ? root.info[win.chosen]?.t ?? "" : "Your bar"; font.pixelSize: BarStyle.px(22); font.weight: Font.Bold }
                        BarText {
                            width: parent.width; wrapMode: Text.Wrap; color: BarStyle.subtext
                            text: win.chosen === "" ? "Drag blocks along the bar, or down here to take them off" : root.isHidden(win.chosen) ? "Arrow up puts it back on the bar" : "Left and right move it, down takes it off"
                        }
                    }
                    EditorTools {
                        id: tools
                        anchors { right: parent.right; rightMargin: 20 } y: 20
                        canUndo: root.undoStack.length > 0; canRedo: root.redoStack.length > 0
                        onUndo: root.undo(); onRedo: root.redo(); onReset: root.resetAll(); onDone: root.open = false
                    }
                    Rectangle {
                        id: shelf
                        x: 20; y: 84; width: parent.width - 40; height: Math.max(92, hiddenFlow.height + 24); radius: BarStyle.radiusMedium
                        color: panel.target ? BarStyle.accentContainer : BarStyle.card
                        Behavior on color { ColorAnimation { duration: BarStyle.motionFast } }
                        BarText { visible: root.layout.hidden.length === 0 && !panel.target; anchors.centerIn: parent; text: "Every block is on the bar"; color: BarStyle.subtext }
                        Flow {
                            id: hiddenFlow
                            x: 12; y: 12; width: parent.width - 24; spacing: 8
                            Repeater {
                                id: hiddenRep
                                model: root.layout.hidden
                                delegate: Item {
                                    id: cell
                                    required property string modelData
                                    readonly property alias face: kept
                                    readonly property real own: kept.width
                                    width: Math.max(kept.width, called.implicitWidth) + 24; height: 68
                                    opacity: win.dragId === modelData ? 0 : 1
                                    Rectangle { anchors.fill: parent; radius: BarStyle.radiusSmall; color: win.chosen === cell.modelData ? BarStyle.accentContainer : over.hovered ? BarStyle.hoverFill : "transparent" }
                                    HoverHandler { id: over }
                                    Piece { id: kept; y: 6; anchors.horizontalCenter: parent.horizontalCenter; blockId: cell.modelData }
                                    BarText { id: called; anchors { bottom: parent.bottom; bottomMargin: 6; horizontalCenter: parent.horizontalCenter } text: root.info[cell.modelData]?.t ?? cell.modelData; font.pixelSize: BarStyle.px(12); color: BarStyle.subtext }
                                }
                            }
                        }
                    }
                }

                // the block in the hand: a live copy of it on a piece of glass, with its name under it
                Item {
                    visible: win.dragItem !== null
                    x: win.px - win.grabX; y: win.py - win.grabY; width: win.heldW; height: win.barH; z: 20
                    Rectangle { anchors { fill: parent; margins: -4 } radius: BarStyle.radiusMedium; color: BarStyle.surface }
                    ShaderEffectSource { anchors.fill: parent; sourceItem: win.dragItem; live: true }
                }
            }
        }
    }
}
