pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.bars

PanelWindow {
    id: win
    required property var host
    screen: Quickshell.screens.find(s => s.name === NiriService.currentOutput) ?? Quickshell.screens[0]
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    anchors { left: true; right: true; top: true; bottom: true }
    WlrLayershell.namespace: "quickshell:umbra-overview"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: host.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    // ---------------- what there is ----------------
    readonly property var spaces: (NiriService.allWorkspaces ?? []).filter(w => w.output === win.screen?.name)
    readonly property var current: spaces.find(w => w.is_active) ?? spaces[0] ?? null
    function windowsOf(ws: var): var {
        const at = w => w.layout?.pos_in_scrolling_layout ?? [999, 1]
        return (NiriService.windows ?? []).filter(w => w.workspace_id === ws.id).sort((a, b) => at(a)[0] - at(b)[0] || at(a)[1] - at(b)[1])
    }
    function iconFor(w: var): string { return AppSearch.windowIcon(w?.app_id ?? "", w?.title ?? "") }
    function nameOf(w: var): string { return !w ? "Window" : AppSearch.isShell(w.app_id) || !w.title ? AppSearch.windowName(w.app_id, w.title) : w.title }
    // Where the windows of a workspace go on its card, in screen pixels and scaled down when the row is wider than the screen.
    function layOut(list: var): var {
        const W = win.width, H = win.height, gap = 16, top = BarStyle.barHeight + 8
        const cols = [], out = []
        for (const w of list) {
            if (w.is_floating || !w.layout?.pos_in_scrolling_layout) continue
            const c = w.layout.pos_in_scrolling_layout[0]
            let col = cols.find(k => k.c === c)
            if (!col) { col = { c: c, w: 0, items: [] }; cols.push(col) }
            col.items.push(w); col.w = Math.max(col.w, w.layout.tile_size?.[0] ?? W / 2)
        }
        const whole = cols.reduce((n, c) => n + c.w + gap, gap), k = Math.min(1, W / Math.max(1, whole))
        let x = gap + Math.max(0, (W / k - whole) / 2)
        for (const col of cols) {
            let y = top + (H - top) * (1 - k) / 2 / k
            for (const w of col.items) {
                const h = w.layout.tile_size?.[1] ?? H - top - gap
                out.push({ id: w.id, w: w, x: x * k, y: y * k, width: col.w * k, height: h * k })
                y += h + gap
            }
            x += col.w + gap
        }
        let n = 0
        for (const w of list) {
            if (out.some(o => o.w.id === w.id)) continue
            const s = w.layout?.tile_size ?? [W * 0.4, H * 0.4], p = w.layout?.tile_pos_in_workspace_view
            out.push({ id: w.id, w: w, x: p ? p[0] : (W - s[0]) / 2 + 40 * n, y: p ? p[1] : (H - s[1]) / 2 + 40 * n, width: s[0], height: s[1] }); n++
        }
        return out
    }

    // ---------------- the cards ----------------
    readonly property int head: 128                                // the search field's room
    readonly property int gapX: 34
    readonly property int gapY: 62                                 // the name stands under each card
    readonly property int n: Math.max(1, spaces.length)
    readonly property int columns: {
        let best = 1, size = 0
        for (let c = 1; c <= n; c++) { const w = sizeFor(c); if (w > size + 1) { size = w; best = c } }
        return best
    }
    function sizeFor(c: int): real {
        const rows = Math.ceil(n / c), w = (width - 120 - (c - 1) * gapX) / c, h = (height - head - 60 - rows * gapY) / rows
        return Math.min(w, h * width / height, width * 0.46)
    }
    readonly property real cardW: Math.floor(sizeFor(columns))
    readonly property real cardH: Math.floor(cardW * height / Math.max(1, width))
    readonly property int rows: Math.ceil(n / columns)
    function cardX(i: int): real {
        const row = Math.floor(i / columns), inRow = row === rows - 1 ? n - row * columns : columns
        return Math.round((width - inRow * cardW - (inRow - 1) * gapX) / 2 + (i % columns) * (cardW + gapX))
    }
    function cardY(i: int): real { return Math.round(head + (height - head - 60 - rows * (cardH + gapY)) / 2 + 20 + Math.floor(i / columns) * (cardH + gapY)) }

    // ---------------- the camera ----------------
    // t = 0: the workspace fills the screen; 1: all of them are in view
    property real t: 0
    property int focusCard: Math.max(0, spaces.findIndex(w => w.id === current?.id))
    NumberAnimation { id: fly; target: win; property: "t"; duration: BarStyle.ms(win.host.open ? 300 : 230); easing.type: win.host.open ? Easing.OutCubic : Easing.InOutCubic; onStopped: if (!win.host.open) win.host.alive = false }
    Component.onCompleted: { fly.to = 1; fly.start(); keys.forceActiveFocus() }
    Connections { target: win.host; function onOpenChanged(): void { fly.stop(); fly.to = win.host.open ? 1 : 0; fly.start() } }
    function goTo(wsId: var, windowId: var): void {
        if (!host.open) return
        const i = spaces.findIndex(w => w.id === wsId)
        if (i >= 0) focusCard = i
        if (windowId >= 0) NiriService.focusWindow(windowId)
        else if (i >= 0) NiriService.send({ Action: { FocusWorkspace: { reference: { Id: wsId } } } })
        host.hide()
    }

    // ---------------- searching and choosing ----------------
    property string query: ""
    onQueryChanged: { const h = hits; if (query !== "") { pickWindow = h.length > 0 ? h[0].id : -1; pickSpace = -1; pickApp = h.length > 0 ? -1 : 0 } else { pickApp = -1; start() } }
    readonly property var hits: { const q = query.trim().toLowerCase(); return q === "" ? [] : (NiriService.windows ?? []).filter(w => ((w.title ?? "") + " " + (w.app_id ?? "")).toLowerCase().includes(q)) }
    readonly property var apps: query.trim() === "" ? [] : AppSearch.fuzzyQuery(query.trim()).slice(0, 5)
    property int pickWindow: -1
    property int pickSpace: -1
    property int pickApp: -1
    function start(): void {
        const mine = current ? layOut(windowsOf(current)) : []
        const w = mine.find(o => o.id === current.active_window_id) ?? mine.find(o => o.w.is_focused) ?? mine[0]
        pickWindow = w?.id ?? -1; pickSpace = w ? -1 : (current?.id ?? -1)
    }
    function choose(): void {
        if (pickApp >= 0) { const a = apps[pickApp]; if (a) { host.hide(); AppSearch.launchEntry(a) } return }
        const w = (NiriService.windows ?? []).find(k => k.id === pickWindow)
        if (w) goTo(w.workspace_id, w.id); else if (pickSpace >= 0) goTo(pickSpace, -1)
    }
    // everything the arrows can stand on, with its middle on the screen
    function spots(): var {
        const out = []
        for (let i = 0; i < spaces.length; i++) {
            const ws = spaces[i], k = cardW / width, list = layOut(windowsOf(ws))
            if (list.length === 0) out.push({ ws: ws.id, win: -1, x: cardX(i) + cardW / 2, y: cardY(i) + cardH / 2 })
            for (const o of list) if (query === "" || hits.some(h => h.id === o.w.id)) out.push({ ws: ws.id, win: o.w.id, x: cardX(i) + (o.x + o.width / 2) * k, y: cardY(i) + (o.y + o.height / 2) * k })
        }
        return out
    }
    function walk(dx: int, dy: int): void {
        if (pickApp >= 0) { if (dx !== 0) { pickApp = Math.max(0, Math.min(apps.length - 1, pickApp + dx)); return } if (dy < 0) return; pickApp = -1; const f = spots()[0]; if (f) { pickWindow = f.win; pickSpace = f.win < 0 ? f.ws : -1 } return }
        const all = spots(), me = all.find(s => pickWindow >= 0 ? s.win === pickWindow : s.win < 0 && s.ws === pickSpace) ?? all[0]
        if (!me) return
        let best = null, far = 1e9
        for (const s of all) {
            const ax = (s.x - me.x) * dx + (s.y - me.y) * dy, off = Math.abs((s.x - me.x) * dy) + Math.abs((s.y - me.y) * dx)
            if (s === me || ax < 4) continue
            const d = ax + off * 2.2
            if (d < far) { far = d; best = s }
        }
        if (best) { pickWindow = best.win; pickSpace = best.win < 0 ? best.ws : -1 }
        else if (dy < 0 && apps.length > 0) { pickWindow = -1; pickSpace = -1; pickApp = 0 }
        else if (dx !== 0) { const i = all.indexOf(me) + dx; if (all[i]) { pickWindow = all[i].win; pickSpace = all[i].win < 0 ? all[i].ws : -1 } }
    }
    function shut(id: int): void { NiriService.closeWindow(id) }

    Item {
        id: keys
        focus: true
        Component.onCompleted: win.start()
        Keys.onPressed: e => {
            const k = e.key
            e.accepted = true
            if (k === Qt.Key_Escape) { if (win.query !== "") win.query = ""; else win.host.hide() }
            else if (k === Qt.Key_Left) win.walk(-1, 0)
            else if (k === Qt.Key_Right) win.walk(1, 0)
            else if (k === Qt.Key_Up) win.walk(0, -1)
            else if (k === Qt.Key_Down) win.walk(0, 1)
            else if (k === Qt.Key_Tab) win.walk(1, 0)
            else if (k === Qt.Key_Backtab) win.walk(-1, 0)
            else if (k === Qt.Key_Return || k === Qt.Key_Enter) win.choose()
            else if (k === Qt.Key_Delete) { if (win.pickWindow >= 0) win.shut(win.pickWindow) }
            else if (k === Qt.Key_Backspace) win.query = e.modifiers & Qt.ControlModifier ? "" : win.query.slice(0, -1)
            else if (win.query === "" && k >= Qt.Key_1 && k <= Qt.Key_9 && win.spaces[k - Qt.Key_1]) win.goTo(win.spaces[k - Qt.Key_1].id, -1)
            else if (e.text !== "" && e.text >= " " && !(e.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)) && !(win.query === "" && e.text === " ")) win.query += e.text
            else e.accepted = false
        }
    }

    // ---------------- drawn ----------------
    readonly property string wallpaper: { const p = Config.options?.background?.wallpaperPath ?? ""; return p === "" ? "" : p.startsWith("file://") ? p : "file://" + p }
    Rectangle { anchors.fill: parent; color: "black"; opacity: Math.min(1, win.t * 3) }
    Image {
        id: soft
        anchors.fill: parent; source: win.wallpaper; sourceSize.height: 180; fillMode: Image.PreserveAspectCrop; asynchronous: false; smooth: true
        opacity: Math.min(1, win.t * 3)
        layer.enabled: true
        layer.effect: MultiEffect { blurEnabled: true; blur: 1; blurMax: 64; autoPaddingEnabled: false; saturation: -0.3; brightness: -0.3 }
    }
    MouseArea { anchors.fill: parent; onClicked: win.host.hide(); property real sum: 0; onWheel: w => { sum += w.angleDelta.y; if (Math.abs(sum) >= 120) { win.walk(sum > 0 ? -1 : 1, 0); sum = 0 } } }

    Item {
        id: stage
        width: win.width; height: win.height
        // the chosen card, blown up to the whole screen, and back
        readonly property real big: win.width / Math.max(1, win.cardW)
        readonly property real zoom: Math.pow(big, 1 - win.t)
        readonly property real k: big > 1 ? (zoom - 1) / (big - 1) : 0          // 1 when it fills the screen
        transform: [
            Scale { xScale: stage.zoom; yScale: stage.zoom },
            Translate { x: -win.cardX(win.focusCard) * stage.zoom * stage.k; y: -win.cardY(win.focusCard) * stage.zoom * stage.k }
        ]

        Repeater {
            model: ScriptModel { values: win.spaces; objectProp: "id" }
            delegate: Item {
                id: card
                required property var modelData
                required property int index
                readonly property bool here: modelData.id === win.current?.id
                readonly property bool aimed: ghost.over === modelData.id
                readonly property var list: win.windowsOf(modelData)
                readonly property var places: win.layOut(list)
                readonly property real k: win.cardW / Math.max(1, win.width)
                readonly property bool fresh: list.length === 0 && !here && index === win.spaces.length - 1     // the one to start a new workspace on
                x: win.cardX(index); y: win.cardY(index); width: win.cardW; height: win.cardH
                Behavior on x { enabled: win.t === 1; NumberAnimation { duration: BarStyle.ms(260); easing.type: BarStyle.settle; easing.overshoot: 0.8 } }
                Behavior on y { enabled: win.t === 1; NumberAnimation { duration: BarStyle.ms(260); easing.type: BarStyle.settle; easing.overshoot: 0.8 } }
                opacity: index === win.focusCard ? 1 : Math.max(0, Math.min(1, win.t * 1.6 - 0.6))
                z: index === win.focusCard ? 1 : 0

                ClippingRectangle {
                    anchors.fill: parent
                    radius: BarStyle.radiusPane * Math.max(0, 1 - stage.k); color: card.fresh ? Qt.rgba(1, 1, 1, area.containsMouse || card.aimed ? 0.12 : 0.06) : BarStyle.surface
                    Behavior on color { ColorAnimation { duration: BarStyle.motionFast } }
                    Image { visible: !card.fresh || card.index === win.focusCard && win.t < 0.98; opacity: card.fresh ? stage.k : 1; anchors.fill: parent; source: win.wallpaper; sourceSize.height: 540; fillMode: Image.PreserveAspectCrop; asynchronous: false }
                    BarIcon { visible: card.fresh; anchors.centerIn: parent; name: "add"; size: Math.round(card.height * 0.18); color: "#ffffff"; opacity: 0.8 * win.t }
                }
                Rectangle {
                    readonly property bool lit: card.aimed || win.pickSpace === card.modelData.id
                    anchors { fill: parent; margins: -5 } radius: BarStyle.radiusPane + 5; color: "transparent"
                    border.width: 3; border.color: lit ? BarStyle.accent : Qt.alpha("#ffffff", card.here ? 0.75 : 0)
                    opacity: win.t; Behavior on border.color { ColorAnimation { duration: BarStyle.motionFast } }
                }
                MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.goTo(card.modelData.id, -1) }

                Repeater {
                    model: ScriptModel { values: card.places; objectProp: "id" }
                    delegate: Item {
                        id: tile
                        required property var modelData
                        readonly property var w: modelData.w
                        readonly property bool out: win.query !== "" && !win.hits.some(h => h.id === w.id)
                        readonly property bool picked: win.pickWindow === w.id
                        x: modelData.x * card.k; y: modelData.y * card.k; width: modelData.width * card.k; height: modelData.height * card.k
                        opacity: ghost.id === w.id ? 0.25 : out ? 0.18 : 1
                        Behavior on opacity { NumberAnimation { duration: BarStyle.motionFast } }
                        Rectangle { visible: tile.picked; anchors { fill: parent; margins: -4 } radius: BarStyle.radiusSmall + 4; color: "transparent"; border.width: 3; border.color: BarStyle.accent; opacity: win.t }
                        ClippingRectangle {
                            anchors.fill: parent; radius: BarStyle.radiusSmall; color: Qt.alpha(BarStyle.surface, 0.82)
                            Image { id: shot; anchors.fill: parent; source: WindowPreviewService.getPreviewUrl(tile.w.id); sourceSize.width: Math.round(Math.max(320, tile.width * 1.25)); fillMode: Image.PreserveAspectCrop; verticalAlignment: Image.AlignTop; asynchronous: true; cache: false; retainWhileLoading: true }
                        }
                        // which app it is, on the lower edge of its picture
                        Rectangle {
                            anchors { horizontalCenter: parent.horizontalCenter; verticalCenter: parent.bottom; verticalCenterOffset: -6 }
                            readonly property int size: Math.max(26, Math.min(46, Math.round(tile.height * 0.2)))
                            width: size; height: size; radius: size * 0.32; color: Qt.alpha(BarStyle.surface, 0.9); opacity: win.t
                            SmartAppIcon { anchors.centerIn: parent; icon: win.iconFor(tile.w); iconSize: Math.round(parent.size * 0.68) }
                        }
                        Rectangle {
                            id: cross
                            visible: opacity > 0; opacity: (hov.containsMouse || cm.containsMouse) && ghost.id < 0 ? 1 : 0
                            Behavior on opacity { NumberAnimation { duration: BarStyle.motionFast } }
                            z: 2; anchors { right: parent.right; top: parent.top; margins: 8 } width: 28; height: 28; radius: 14; color: cm.containsMouse ? BarStyle.danger : Qt.rgba(0, 0, 0, 0.6)
                            BarIcon { anchors.centerIn: parent; name: "close"; size: 18; color: "#ffffff" }
                            MouseArea { id: cm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.shut(tile.w.id) }
                        }
                        MouseArea {
                            id: hov
                            anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; acceptedButtons: Qt.LeftButton | Qt.MiddleButton; preventStealing: true
                            property point from
                            onPressed: m => { from = Qt.point(m.x, m.y) }
                            onPositionChanged: m => {
                                if (!pressed) { if (win.query === "" && win.t === 1) { win.pickWindow = tile.w.id; win.pickSpace = -1 } return }
                                if (ghost.id < 0 && pressedButtons & Qt.LeftButton && Math.abs(m.x - from.x) + Math.abs(m.y - from.y) > 10) ghost.lift(tile, shot.source, from)
                                if (ghost.id === tile.w.id) ghost.move(mapToItem(null, m.x, m.y))
                            }
                            onReleased: m => { if (ghost.id === tile.w.id) ghost.drop(card.modelData.id); else if (containsMouse) { if (m.button === Qt.MiddleButton) win.shut(tile.w.id); else win.goTo(card.modelData.id, tile.w.id) } }
                            onCanceled: ghost.id = -1
                        }
                    }
                }
                BarText {
                    y: parent.height + 14; width: parent.width; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
                    text: { if (card.fresh) return "New"; const w = card.list.find(k => k.id === (win.pickWindow)); return w ? win.nameOf(w) : card.modelData.name || "Workspace " + card.modelData.idx }
                    font.pixelSize: BarStyle.px(15); font.weight: card.here ? Font.Bold : Font.Medium; color: "#ffffff"; opacity: win.t * (card.here || card.list.some(k => k.id === win.pickWindow) ? 1 : 0.75)
                }
            }
        }
    }

    // the window under the pointer while it is being moved
    Item {
        id: ghost
        property int id: -1
        property int over: -1
        property string picture: ""
        property point grip
        visible: id >= 0; opacity: 0.92; scale: 0.9; rotation: -1.5
        function lift(t: var, src: var, at: point): void { width = t.width; height = t.height; picture = String(src); grip = at; id = t.w.id }
        function move(p: point): void {
            x = p.x - grip.x; y = p.y - grip.y
            over = win.spaces.find((w, i) => p.x >= win.cardX(i) && p.x < win.cardX(i) + win.cardW && p.y >= win.cardY(i) && p.y < win.cardY(i) + win.cardH)?.id ?? -1
        }
        function drop(home: int): void {
            if (over >= 0 && over !== home) NiriService.send({ Action: { MoveWindowToWorkspace: { window_id: id, reference: { Id: over }, focus: false } } })
            id = -1; over = -1
        }
        ClippingRectangle { anchors.fill: parent; radius: BarStyle.radiusMedium; color: BarStyle.surface; Image { anchors.fill: parent; source: ghost.id >= 0 ? ghost.picture : ""; sourceSize.width: 480; fillMode: Image.PreserveAspectCrop; verticalAlignment: Image.AlignTop } }
    }

    // ---------------- the search ----------------
    // one line: what is typed, and the apps that fit beside it
    Rectangle {
        id: field
        width: results.visible ? results.x + results.width + 10 : 420; height: 56; radius: 28
        Behavior on width { NumberAnimation { duration: BarStyle.motionNormal; easing.type: Easing.OutCubic } }
        x: Math.round((win.width - width) / 2); y: Math.round(44 - 40 * (1 - win.t)); opacity: win.t; clip: true
        color: Qt.alpha(BarStyle.surface, 0.9)
        MouseArea { anchors.fill: parent }
        BarIcon { x: 18; anchors.verticalCenter: parent.verticalCenter; name: "search"; size: 22; color: BarStyle.subtext }
        BarText {
            id: typed
            x: 52; anchors.verticalCenter: parent.verticalCenter; width: Math.min(implicitWidth, 340); elide: Text.ElideLeft
            text: win.query || "Search windows and apps"; color: win.query ? BarStyle.text : BarStyle.subtext; font.pixelSize: BarStyle.px(16)
            Rectangle {
                x: win.query ? parent.width + 2 : -3; y: 1; width: 2; height: parent.height - 2; color: BarStyle.accent
                SequentialAnimation on opacity { running: win.host.open; loops: Animation.Infinite; PauseAnimation { duration: 500 } NumberAnimation { to: 0; duration: 120 } PauseAnimation { duration: 380 } NumberAnimation { to: 1; duration: 120 } }
            }
        }
        Row {
            id: results
            visible: win.apps.length > 0
            x: 52 + Math.max(110, typed.width) + 20; anchors.verticalCenter: parent.verticalCenter; spacing: 4
            Repeater {
                model: win.apps
                delegate: Rectangle {
                    id: app
                    required property var modelData
                    required property int index
                    readonly property bool on: win.pickApp === index
                    width: 48 + name.width; height: 40; radius: 20; color: on ? BarStyle.accent : ah.hovered ? BarStyle.cardHigh : "transparent"
                    SmartAppIcon { x: 10; anchors.verticalCenter: parent.verticalCenter; icon: app.modelData.icon ?? ""; iconSize: 24 }
                    BarText { id: name; x: 40; anchors.verticalCenter: parent.verticalCenter; width: Math.min(implicitWidth, 120); elide: Text.ElideRight; text: app.modelData.name ?? ""; color: app.on ? BarStyle.onAccent : BarStyle.text }
                    HoverHandler { id: ah; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: { win.pickApp = app.index; win.choose() } }
                }
            }
        }
    }
}
