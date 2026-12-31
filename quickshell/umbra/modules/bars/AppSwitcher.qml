pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets

// The window switcher, most recently used first: turned cards one behind the other, the chosen one in front (Flip).
//  - Alt+Tab (niri bind -> `ipc call switcher next`): each press moves along, releasing Alt switches.
//  - `ipc call switcher toggle` (the "Windows" buttons): stays open for the mouse. Click
//    switches, wheel moves, middle click closes a window, click outside leaves.
// Until a picture arrives there is the app icon.
Scope {
    id: root

    property bool open: false
    property bool sticky: false
    property int index: 0
    property var entries: []

    property int turn: 0                    // like index, but it counts on past the ends, so the stack turns the way it was asked to

    // Settings > Extras: the flip, the windows side by side ("row"), only names ("list"), or nothing at all, it just switches ("none")
    readonly property string look: { const l = Config.options?.bars?.extras?.tabs?.look ?? "flip"; return ["row", "list", "none"].includes(l) ? l : "flip" }
    readonly property bool previews: look === "flip" || look === "row"
    // the window pictures are made ready before the first press
    Component.onCompleted: WindowPreviewService.initialize()
    readonly property int staleMs: 45000

    function iconFor(w: var): string { return AppSearch.windowIcon(w?.app_id ?? "", w?.title ?? "") }
    function nameOf(w: var): string { return !w ? "Window" : AppSearch.isShell(w.app_id) || !w.title ? AppSearch.windowName(w.app_id, w.title) : w.title }

    // The windows in most-recently-used order, snapshotted when the switcher opens.
    function snapshot(): var {
        const all = NiriService.windows ?? []
        const byId = {}
        for (const w of all) byId[w.id] = w
        const out = []
        for (const id of NiriService.mruWindowIds ?? []) if (byId[id]) { out.push(byId[id]); delete byId[id] }
        for (const w of all) if (byId[w.id]) out.push(w)
        return out
    }
    function refreshPreviews(list: var): void {
        if (!root.previews) return
        WindowPreviewService.initialize()
        const now = Date.now()
        const stale = list.filter(w => { const c = WindowPreviewService.previewCache[w.id]; return !c || now - c.timestamp > root.staleMs }).map(w => w.id)
        if (stale.length > 0) WindowPreviewService.captureIds(stale)
    }
    function begin(sticky: bool, start: int): bool {
        if (NiriService.inOverview || GlobalStates.screenLocked) return false
        const list = root.snapshot()
        if (list.length < 1 || (!sticky && list.length < 2)) return false
        BarState.closeAll()
        root.entries = list
        root.sticky = sticky
        root.index = Math.max(0, Math.min(list.length - 1, start < 0 ? list.length + start : start))
        root.turn = root.index
        root.revealed = true
        root.open = true
        root.refreshPreviews(list)
        return true
    }
    function step(by: int): void {
        const n = root.entries.length
        if (n > 0) { root.index = (root.index + by + n) % n; root.turn += by }
        if (!root.sticky) idle.restart()
    }
    // Like niri's own switcher: the first press only selects the previous window and Alt's release lands on
    // it, so a quick tap switches with nothing on screen. The list fades in only if Alt is still held after a
    // moment, or at the second press. The surface is mapped (but invisible) from the first press, to see Alt let go.
    property bool revealed: false
    readonly property int revealMs: 150
    Timer { id: revealTimer; interval: root.revealMs; onTriggered: root.revealed = true }
    function show(by: int): void {
        if (root.open) { root.step(by); root.revealed = true; return }
        if (NiriService.inOverview || GlobalStates.screenLocked) return
        const list = root.snapshot()
        if (list.length < 2) return
        BarState.closeAll()
        root.entries = list
        root.sticky = false
        root.index = by > 0 ? 1 : list.length - 1
        root.turn = root.index
        root.revealed = false
        root.open = true
        revealTimer.restart()
        idle.restart()
        root.refreshPreviews(list)
    }
    function commit(): void {
        idle.stop(); revealTimer.stop()
        const w = root.entries[root.index]
        root.open = false
        root.revealed = false
        if (w) NiriService.focusWindow(w.id)
    }
    Connections { target: BarState; function onCloseOverlays() { root.cancel() } }
    function cancel(): void {
        idle.stop(); revealTimer.stop()
        root.open = false
        root.revealed = false
    }
    function closeWindow(i: int): void {
        const w = root.entries[i]
        if (!w) return
        Quickshell.execDetached(["niri", "msg", "action", "close-window", "--id", String(w.id)])
        const next = root.entries.filter((_, k) => k !== i)
        if (next.length === 0) { root.cancel(); return }
        // a closed one before the chosen one: that stays in front
        root.index = Math.min(i < root.index ? root.index - 1 : root.index, next.length - 1)
        root.turn = root.index
        root.entries = next
    }

    // If the release of Alt is never seen (a very quick tap), an untouched list still lands somewhere.
    Timer { id: idle; interval: 1800; onTriggered: root.commit() }

    KeyListener {
        name: "switcher"
        onPressed: word => {
            if (word === "next") root.show(1)
            else if (word === "prev") root.show(-1)
            else if (word === "toggle") { if (root.open) root.cancel(); else root.begin(true, 1) }
        }
    }

    IpcHandler {
        target: "switcher"
        function next(): void { root.show(1) }
        function prev(): void { root.show(-1) }
        function toggle(): void { if (root.open) root.cancel(); else root.begin(true, 1) }
        function commit(): void { if (root.open) root.commit() }
        function cancel(): void { root.cancel() }
    }

    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: win
            required property var modelData
            readonly property bool mine: Quickshell.screens.length < 2 || win.modelData.name === NiriService.currentOutput

            screen: modelData
            visible: root.open && win.mine
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            anchors { left: true; right: true; top: true; bottom: true }
            WlrLayershell.namespace: "quickshell:umbra-switcher"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: win.visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

            Rectangle {
                id: veil
                anchors.fill: parent
                color: "black"
                opacity: root.revealed ? ({ list: 0.22, none: 0, row: 0.45 })[root.look] ?? (BarStyle.blur ? 0.55 : 0.72) : 0
                Behavior on opacity { NumberAnimation { duration: BarStyle.ms(160) } }
            }
            MouseArea { anchors.fill: parent; enabled: root.revealed; onClicked: root.cancel(); onWheel: wheel => root.step(wheel.angleDelta.y > 0 ? -1 : 1) }

            Item {
                id: keys
                focus: true
                Keys.onPressed: event => {
                    if (event.key === Qt.Key_Escape) { root.cancel(); event.accepted = true }
                    else if (event.key === Qt.Key_Tab) { root.step((event.modifiers & Qt.ShiftModifier) ? -1 : 1); event.accepted = true }
                    else if ([Qt.Key_Backtab, Qt.Key_Left, Qt.Key_Up].includes(event.key)) { root.step(-1); event.accepted = true }
                    else if (event.key === Qt.Key_Right || event.key === Qt.Key_Down) { root.step(1); event.accepted = true }
                    else if (event.key === Qt.Key_Delete || event.key === Qt.Key_W) { root.closeWindow(root.index); event.accepted = true }
                    else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) { root.commit(); event.accepted = true }
                }
                Keys.onReleased: event => {
                    if (event.key === Qt.Key_Alt && !event.isAutoRepeat && !root.sticky) { root.commit(); event.accepted = true }
                }
            }
            onVisibleChanged: if (visible) keys.forceActiveFocus()

            BackgroundEffect.blurRegion: Region { item: BarStyle.blur && root.revealed && root.look === "flip" ? veil : null }
            SoftWallpaper { id: wall; screen: Qt.size(win.width, win.height); on: BarStyle.blur && root.open && root.look !== "flip" }
            Loader { anchors.fill: parent; active: root.open && win.mine && root.look !== "none"; sourceComponent: ({ list: listLook, row: rowLook })[root.look] ?? flipLook }

            // ---- Circle: all windows round a circle, the chosen one in front
            Component {
                id: flipLook
                Item {
                    id: box
                    readonly property real k: Math.min(1.6, win.width / 1920, win.height / 1080)
                    readonly property var w: root.entries[root.index] ?? null
                    Loader {
                        id: stack
                        anchors.fill: parent
                        property bool plain: WindowPreviewService.plug === null
                        source: plain ? "FlipCardsPlain.qml" : "FlipCards.qml"
                        onStatusChanged: if (status === Loader.Error) plain = true       // an older plugin without the cards
                        onLoaded: { item.owner = root; item.tall = Qt.binding(() => Math.round(460 * box.k)) }
                    }
                    Connections {
                        target: stack.item
                        function onChosen(i: int): void { if (i < 0) root.cancel(); else { root.index = i; root.commit() } }
                        function onClosed(i: int): void { root.closeWindow(i) }
                        function onRolled(by: int): void { root.step(by) }
                    }
                    // what it is, under the front one
                    Row {
                        x: Math.round((box.width - width) / 2); y: Math.round(box.height / 2 + (stack.item?.drop ?? 0) + 230 * box.k + 30 * box.k); spacing: 14
                        opacity: root.revealed ? 1 : 0; Behavior on opacity { NumberAnimation { duration: BarStyle.ms(140) } }
                        SmartAppIcon { anchors.verticalCenter: parent.verticalCenter; icon: root.iconFor(box.w); iconSize: 38 }
                        BarText {
                            anchors.verticalCenter: parent.verticalCenter; width: Math.min(implicitWidth, 760 * box.k); elide: Text.ElideRight; textFormat: Text.PlainText
                            text: root.nameOf(box.w); font.pixelSize: BarStyle.px(23); font.weight: Font.Bold; color: "#ffffff"
                        }
                    }
                }
            }

            // ---- Row: the windows side by side in their own shapes, as large as they fit
            Component {
                id: rowLook
                Item {
                    id: box
                    readonly property int n: root.entries.length
                    readonly property real k: Math.min(1, win.width / 1920, win.height / 1080)
                    readonly property int pad: 14                       // the plate round a window
                    readonly property int foot: 46                      // its name
                    readonly property real room: win.width - 160 * k
                    function shape(w: var): real { const s = w?.layout?.window_size ?? [16, 9]; return Math.max(0.6, Math.min(1.9, s[0] / Math.max(1, s[1]))) }
                    // one line as long as they stay large in it, then two, three. Worked out once, when a window comes or goes
                    readonly property var plan: {
                        const all = root.entries.map(w => shape(w)), n = all.length
                        let best = null
                        for (let rows = 1; rows <= Math.min(4, n); rows++) {
                            const per = Math.ceil(n / rows), lines = []
                            for (let i = 0; i < n; i += per) lines.push(all.slice(i, i + per))
                            let h = Math.min(430 * k, (win.height - 150 * k) / lines.length - 2 * pad - foot)
                            for (const l of lines) h = Math.min(h, (room - l.length * 2 * pad) / l.reduce((a, x) => a + x, 0))
                            if (!best || h > best.h * 1.45) best = { h: Math.floor(h), lines: lines }
                        }
                        if (!best) return { w: 0, h: 0, at: [] }
                        const H = best.h, line = H + 2 * pad + foot, wide = l => l.reduce((a, x) => a + Math.round(x * H) + 2 * pad, 0), W = Math.max(...best.lines.map(wide)), at = []
                        best.lines.forEach((l, r) => { let x = Math.round((W - wide(l)) / 2); for (const a of l) { const w = Math.round(a * H); at.push({ x: x, y: r * line, w: w + 2 * pad, h: line }); x += w + 2 * pad } })
                        return { w: W, h: best.lines.length * line, at: at }
                    }
                    Item {
                        id: panel
                        anchors.centerIn: parent; width: box.plan.w + 32; height: box.plan.h + 32
                        opacity: root.revealed ? 1 : 0; scale: root.revealed ? 1 : 0.97
                        Behavior on opacity { NumberAnimation { duration: BarStyle.ms(110) } }
                        Behavior on scale { NumberAnimation { duration: BarStyle.ms(150); easing.type: Easing.OutCubic } }
                        GlassPane { anchors.fill: parent; backdrop: wall.ready ? wall : null; bend: 0; origin: Qt.point(parent.x, parent.y) }
                        // the plate slides to the chosen one
                        Rectangle {
                            readonly property var to: box.plan.at[root.index] ?? { x: 0, y: 0, w: 0, h: 0 }
                            x: 16 + to.x; y: 16 + to.y; width: to.w; height: to.h; radius: BarStyle.radiusMedium + 4; color: BarStyle.accent
                            component Glide: NumberAnimation { duration: BarStyle.ms(150); easing.type: Easing.OutCubic }
                            Behavior on x { enabled: root.revealed; Glide {} }
                            Behavior on y { enabled: root.revealed; Glide {} }
                            Behavior on width { enabled: root.revealed; Glide {} }
                        }
                        Repeater {
                            model: ScriptModel { values: root.entries; objectProp: "id" }
                            delegate: Item {
                                id: one
                                required property var modelData
                                required property int index
                                readonly property bool picked: root.index === index
                                readonly property var at: box.plan.at[index] ?? { x: 0, y: 0, w: 0, h: 0 }
                                readonly property color ink: picked ? BarStyle.inkOnAccent : BarStyle.text
                                x: 16 + at.x; y: 16 + at.y; width: at.w; height: at.h
                                Rectangle { anchors { fill: parent; margins: 4 } radius: BarStyle.radiusMedium; color: BarStyle.card; visible: hover.hovered && !one.picked }
                                Item {
                                    x: box.pad; y: box.pad; width: parent.width - 2 * box.pad; height: parent.height - 2 * box.pad - box.foot + 8
                                    Rectangle { anchors.fill: parent; radius: BarStyle.radiusMedium; color: BarStyle.cardHighSolid; visible: !shot.ready; SmartAppIcon { anchors.centerIn: parent; icon: root.iconFor(one.modelData); iconSize: Math.min(96, parent.height * 0.4) } }
                                    WindowShot { id: shot; anchors.fill: parent; win: one.modelData.id; live: one.picked && root.revealed; radius: BarStyle.radiusMedium }
                                }
                                Row {
                                    anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 11 } spacing: 9
                                    SmartAppIcon { anchors.verticalCenter: parent.verticalCenter; icon: root.iconFor(one.modelData); iconSize: 26 }
                                    BarText {
                                        anchors.verticalCenter: parent.verticalCenter; width: Math.min(implicitWidth, one.width - 2 * box.pad - 36); elide: Text.ElideRight; textFormat: Text.PlainText
                                        text: root.nameOf(one.modelData); font.pixelSize: BarStyle.px(15); font.weight: one.picked ? Font.Bold : Font.Medium; color: one.ink
                                    }
                                }
                                HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
                                TapHandler { onTapped: { root.index = one.index; root.commit() } }
                                TapHandler { acceptedButtons: Qt.MiddleButton; onTapped: root.closeWindow(one.index) }
                                PanelButton { visible: hover.hovered && root.sticky; anchors { right: parent.right; top: parent.top; margins: box.pad + 6 } size: 30; iconSize: 18; icon: "close"; onTapped: root.closeWindow(one.index) }
                            }
                        }
                    }
                }
            }

            // ---- List: a line for each window
            Component {
                id: listLook
                Item {
                    Rectangle {
                        id: panel
                        readonly property int line: 48
                        anchors.centerIn: parent
                        width: Math.min(win.width - 80, 620); height: Math.min(win.height - 160, root.entries.length * line + 20)
                        radius: BarStyle.radiusPane; color: "transparent"
                        opacity: root.revealed ? 1 : 0
                        scale: root.revealed ? 1 : 0.97
                        Behavior on opacity { NumberAnimation { duration: BarStyle.ms(110) } }
                        Behavior on scale { NumberAnimation { duration: BarStyle.ms(130); easing.type: Easing.OutCubic } }
                        GlassPane { anchors.fill: parent; backdrop: wall.ready ? wall : null; bend: 0; origin: Qt.point(parent.x, parent.y) }
                        ListView {
                            anchors { fill: parent; margins: 10 }
                            clip: true; model: root.entries; currentIndex: root.index; boundsBehavior: Flickable.StopAtBounds
                            highlightMoveDuration: BarStyle.ms(130); highlightMoveVelocity: -1
                            onCurrentIndexChanged: positionViewAtIndex(currentIndex, ListView.Contain)
                            highlight: Rectangle { radius: BarStyle.radiusMedium; color: BarStyle.accent }
                            delegate: Item {
                                id: line
                                required property var modelData
                                required property int index
                                width: ListView.view.width; height: panel.line
                                SmartAppIcon { x: 12; anchors.verticalCenter: parent.verticalCenter; icon: root.iconFor(line.modelData); iconSize: 28 }
                                BarText { x: 54; width: parent.width - x - 16; anchors.verticalCenter: parent.verticalCenter; elide: Text.ElideRight; textFormat: Text.PlainText
                                    text: root.nameOf(line.modelData); color: root.index === line.index ? BarStyle.inkOnAccent : BarStyle.text }
                                MouseArea {
                                    anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                                    // moving the pointer selects; a pointer that merely sits there does not
                                    onPositionChanged: if (root.index !== line.index) root.index = line.index
                                    onClicked: mouse => { if (mouse.button === Qt.LeftButton) { root.index = line.index; root.commit() } else root.closeWindow(line.index) }
                                    onWheel: wheel => root.step(wheel.angleDelta.y > 0 ? -1 : 1)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
