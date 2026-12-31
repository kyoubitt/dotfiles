pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets
import qs
import qs.modules.common
import qs.modules.lockScreen
import qs.modules.settings
import qs.services
import "../settings/SettingsSearch.js" as Search

// The shell's settings: headings down the left, one of them open with its pages, and cards of rows on the right. What is on
// the pages is in SettingsPages, how a row looks and works in SettingsItem. Keys: up and down move, right opens a heading and then
// the page, left closes it; Tab changes sides. On a row left, right and Enter change it. Typing searches. Layout after ilyamiro's settings window (umbra,
// AGPL-3.0: sidebar, grouped rows, search that jumps to the row) and iNiR's (page header, search scoring).
// `ipc call settings toggle|open|close|page <name>`.
Scope {
    id: root
    readonly property string theme: Themes.current      // kept awake: it passes a picked accent on to the apps

    property bool open: false
    property int page: 0
    property string heading: ""            // the heading whose pages are listed
    onPageChanged: heading = book.list[page].head
    property string tzInfo: ""
    property string rebinding: ""          // the shortcut being changed
    readonly property var keyNames: ({ [Qt.Key_Left]: "Left", [Qt.Key_Right]: "Right", [Qt.Key_Up]: "Up", [Qt.Key_Down]: "Down", [Qt.Key_Return]: "Return", [Qt.Key_Enter]: "Return",
        [Qt.Key_Space]: "Space", [Qt.Key_Tab]: "Tab", [Qt.Key_Backspace]: "BackSpace", [Qt.Key_Delete]: "Delete", [Qt.Key_Home]: "Home", [Qt.Key_End]: "End",
        [Qt.Key_PageUp]: "Page_Up", [Qt.Key_PageDown]: "Page_Down", [Qt.Key_Print]: "Print", [Qt.Key_Minus]: "Minus", [Qt.Key_Equal]: "Equal", [Qt.Key_Comma]: "Comma",
        [Qt.Key_Period]: "Period", [Qt.Key_Slash]: "Slash", [Qt.Key_Semicolon]: "Semicolon", [Qt.Key_Apostrophe]: "Apostrophe", [Qt.Key_QuoteLeft]: "Grave",
        [Qt.Key_BracketLeft]: "BracketLeft", [Qt.Key_BracketRight]: "BracketRight", [Qt.Key_Backslash]: "Backslash" })
    // The keys of a key press as niri writes them, or "" while only modifiers are down.
    function comboOf(e: var): string {
        let k = root.keyNames[e.key] ?? ""
        if (k === "" && e.key >= Qt.Key_A && e.key <= Qt.Key_Z) k = String.fromCharCode(e.key)
        if (k === "" && e.key >= Qt.Key_0 && e.key <= Qt.Key_9) k = String.fromCharCode(e.key)
        if (k === "" && e.key >= Qt.Key_F1 && e.key <= Qt.Key_F12) k = "F" + (e.key - Qt.Key_F1 + 1)
        if (k === "") return ""
        const m = []
        if (e.modifiers & Qt.MetaModifier) m.push("Mod")
        if (e.modifiers & Qt.ControlModifier) m.push("Ctrl")
        if (e.modifiers & Qt.AltModifier) m.push("Alt")
        if (e.modifiers & Qt.ShiftModifier) m.push("Shift")
        return m.concat([k]).join("+")
    }
    onOpenChanged: { GlobalStates.settingsOpen = root.open; if (root.open) { BarState.closeAll(); root.rebinding = ""; NiriBinds.reload(); tzProc.running = true; goBack.stop() } else if (root.beside) goBack.restart() }
    Connections { target: GlobalStates; function onSettingsOpenChanged() { root.open = GlobalStates.settingsOpen } }

    function show(name: string): void { const i = book.find(name); if (i >= 0) { root.page = i; root.heading = book.list[i].head; root.open = true } }
    Connections { target: BarState; function onSettingsPage(name) { root.show(name) } function onSettingsRow(id) { root.wanted = id; root.open = true; root.rowWanted() } }
    property string wanted: ""             // the row to go to, asked for from outside
    signal rowWanted()

    IpcHandler {
        target: "settings"
        function toggle(): void { root.open = !root.open }
        function open(): void { root.open = true }
        function close(): void { root.open = false }
        function theme(id: string): void { Themes.pick(id) }
        function page(name: string): void { root.show(name) }
        function look(name: string): void { if (BarStyle.looks.some(k => k.v === name)) Config.setNestedValue("bars.glass.style", name); else BarStyle.nextLook() }
    }

    SettingsPages { id: book }
    readonly property var pages: book.list

    Process {
        id: tzProc
        command: ["sh", "-c", "timedatectl show -p Timezone -p NTP --value | paste -sd'|' | sed 's/|/   ·   automatic time: /'"]
        stdout: StdioCollector { onStreamFinished: root.tzInfo = text.trim() }
    }

    // It closes for whatever wants the screen: another panel, the overview, the lock screen.
    readonly property bool taken: BarState.sidebar !== "" || GlobalStates.barPopup !== null || GlobalStates.searchOpen || GlobalStates.sessionOpen || NiriService.inOverview || GlobalStates.screenLocked
    onTakenChanged: if (taken) root.open = false
    property real p: 0                     // how far the panel is out of its edge
    // On a wide screen the panel stands beside your windows: this takes the room, so they move over and stay in sight.
    readonly property int wide: Math.round(Math.min(880, room * 0.62))
    readonly property int room: screen?.width ?? 1920
    readonly property var screen: Quickshell.screens.find(s => s.name === NiriService.currentOutput) ?? Quickshell.screens[0]
    readonly property bool beside: room >= 1500
    // niri gives the windows their width back when the room is free again, but leaves the first one where it was pushed to. Full
    // width and back again, without a frame in between, takes it to the edge and keeps every width as it was.
    readonly property var front: (NiriService.windows ?? []).find(w => w.is_focused) ?? null
    Timer {
        id: goBack
        interval: 90
        onTriggered: {
            const at = root.front?.layout
            if (root.front?.is_floating || at?.pos_in_scrolling_layout?.[0] !== 1 || at.tile_size[0] > root.room - 40) return
            NiriService.send({ Action: { MaximizeColumn: {} } }); NiriService.send({ Action: { MaximizeColumn: {} } })
        }
    }
    LazyLoader {
        active: root.open && root.beside
        component: PanelWindow {
            screen: root.screen
            color: "transparent"
            anchors { left: true; top: true; bottom: true }
            implicitWidth: 1; exclusiveZone: root.wide
            WlrLayershell.namespace: "quickshell:umbra-settings-room"
            WlrLayershell.layer: WlrLayer.Bottom          // after the bar, which keeps its full width
            mask: Region {}
        }
    }
    LazyLoader {
        active: root.open || root.p > 0.001
        component: PanelWindow {
            id: win
            screen: root.screen
            visible: true
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            anchors { left: true; right: true; top: true; bottom: true }
            WlrLayershell.namespace: "quickshell:umbra-settings"
            WlrLayershell.layer: WlrLayer.Overlay
            // the password window needs the keys while it asks
            WlrLayershell.keyboardFocus: !root.open || PolkitService.active ? WlrKeyboardFocus.None : typing ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.OnDemand
            // Beside your windows the keys are the panel's until the pointer leaves it for them or you click there, and again when it
            // comes back. A pointer that was never on the panel changes nothing, so you can open it by a shortcut and type.
            property bool typing: true
            property bool visited: false
            mask: Region { item: root.open && typing ? outside : sheet }

            // Slides once the first frames are there, so nothing jumps.
            property bool ready: false
            FrameAnimation { property int seen: 0; running: !win.ready; onTriggered: if (++seen > 1) win.ready = true }
            readonly property bool out: ready && root.open
            onOutChanged: {
                slide.stop()
                slide.to = out ? 1 : 0; slide.duration = out ? BarStyle.motionSlow : BarStyle.motionNormal; slide.easing.type = out ? Easing.OutExpo : Easing.InCubic
                slide.start()
            }
            NumberAnimation { id: slide; target: root; property: "p" }

            // the bar stays within reach
            MouseArea { id: outside; y: BarStyle.barHeight; width: parent.width; height: parent.height - y; hoverEnabled: root.beside; onPositionChanged: if (root.beside && win.visited) win.typing = false; onClicked: if (root.beside) win.typing = false; else root.open = false }
            SoftWallpaper { id: paper; screen: Qt.size(win.width, win.height); on: BarStyle.blur }
            GlassSheet { id: sheet; wall: paper; edge: "left"; visible: width > 0; y: BarStyle.barHeight + BarStyle.flare + 8; width: Math.round(view.width * root.p); height: win.height - y - BarStyle.flare - 8; color: BarStyle.glassSide }
            BackgroundEffect.blurRegion: SheetBlur { sheet: sheet }

            Item {
                x: 0; y: sheet.y; width: sheet.width; height: sheet.height; clip: true
                MouseArea { anchors.fill: parent }
                HoverHandler { onHoveredChanged: if (hovered) win.typing = win.visited = true }
                TouchSense {}
                // push it back into its edge
                DragHandler {
                    target: null; acceptedDevices: PointerDevice.TouchScreen; yAxis.enabled: false; dragThreshold: 24
                    onActiveChanged: if (!active && persistentTranslation.x < -60) root.open = false; else if (active) persistentTranslation = Qt.vector2d(0, 0)
                }

            // the page keeps its full size and moves out together with the edge
            Item {
                id: view
                objectName: "settingsView"
                width: root.wide; height: parent.height
                x: parent.width - width
                focus: true
                Component.onCompleted: if (root.wanted !== "") goWanted()

                property string query: ""
                property string highlightId: ""
                property var rows: ({})                // rowId -> the row, for jumping to it
                property bool picking: false            // choosing a profile picture
                property string focusId: ""             // the row the keyboard is on
                property var flicks: ({})              // page index -> its Flickable
                property string pendingId: ""
                property int tries: 0
                property int picked: 0                 // the selected search result
                readonly property var results: Search.search(index, view.query)
                readonly property var index: Search.buildIndex(root.pages, NiriBinds.list.map(b => ({ name: NiriBinds.nameOf(b), key: b.key })))
                readonly property bool searching: query.trim().length > 0
                onQueryChanged: picked = 0

                // what Reset page puts back: every row of this page that has a default
                readonly property var resettable: {
                    const out = []
                    for (const g of root.pages[root.page].groups) for (const r of g.rows) {
                        if (r.keep) out.push({ path: "bars.theme", def: "wallpaper" })
                        else if (r.t === "swatches") out.push({ path: "colours.accent", def: "" })
                        else if (r.path && r.def !== undefined) out.push({ path: r.path, def: r.def })
                    }
                    return out
                }
                function resetPage(): void { for (const r of view.resettable) { if (r.path !== "bars.theme") Config.setNestedValue(r.path, r.def); else if (Themes.current !== r.def) Themes.pick(r.def) } }

                function jump(e: var): void {
                    searchIn.text = ""
                    view.forceActiveFocus()
                    root.page = e.page
                    view.pendingId = e.id
                    view.tries = 0
                    jumpTimer.restart()
                }
                function goWanted(): void { const id = root.wanted, at = /^p(\d+)g/.exec(id); root.wanted = ""; if (at) jump({ id: id, page: Number(at[1]) }) }
                Connections { target: root; function onRowWanted() { view.goWanted() } }
                Timer {
                    id: jumpTimer
                    interval: 50
                    onTriggered: {
                        const row = view.rows[view.pendingId]
                        const flick = view.flicks[root.page]
                        if (!row || !flick) { if (view.tries++ < 14) jumpTimer.restart(); return }
                        const y = row.mapToItem(flick.contentItem, 0, 0).y
                        scrollAnim.stop()
                        scrollAnim.target = flick
                        scrollAnim.to = Math.max(0, Math.min(y - flick.height / 2 + row.height / 2, flick.contentHeight - flick.height))
                        scrollAnim.start()
                        view.highlightId = ""
                        view.highlightId = view.pendingId
                    }
                }
                NumberAnimation { id: scrollAnim; property: "contentY"; duration: BarStyle.ms(260); easing.type: Easing.OutCubic }

                // the rows of this page from top to bottom
                function walk(by: int): void {
                    const flick = view.flicks[root.page]
                    if (!flick) return
                    const y = id => view.rows[id].mapToItem(flick.contentItem, 0, 0).y
                    const ids = Object.keys(view.rows).filter(id => id.startsWith("p" + root.page + "g") && view.rows[id].usable).sort((a, b) => y(a) - y(b))
                    if (ids.length === 0) return
                    const at = ids.indexOf(view.focusId)
                    view.focusId = ids[at < 0 ? (by > 0 ? 0 : ids.length - 1) : Math.max(0, Math.min(ids.length - 1, at + by))]
                    const row = view.rows[view.focusId], top = y(view.focusId)
                    const to = top < flick.contentY + 30 ? top - 60 : top + row.height > flick.contentY + flick.height - 30 ? top + row.height - flick.height + 60 : flick.contentY
                    scrollAnim.stop(); scrollAnim.target = flick; scrollAnim.to = Math.max(0, Math.min(to, flick.contentHeight - flick.height)); scrollAnim.start()
                }
                Connections { target: root; function onPageChanged() { view.focusId = "" } }
                // typing anywhere starts a search; Ctrl+K or / goes to the box
                Keys.onPressed: event => {
                    if (searchIn.activeFocus || root.rebinding !== "") return
                    if (event.key === Qt.Key_Escape) { root.open = false; event.accepted = true; return }
                    const on = view.rows[view.focusId] ?? null
                    const goes = [Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space].includes(event.key), by = event.key === Qt.Key_Down ? 1 : event.key === Qt.Key_Up ? -1 : 0
                    const enter = () => { nav.cursor = -1; view.walk(1) }
                    if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) { if (on) { view.focusId = ""; nav.cursor = nav.here } else enter(); event.accepted = true; return }
                    if (event.key === Qt.Key_PageDown || event.key === Qt.Key_PageUp) { const n = root.pages.length; nav.cursor = -1; root.page = (root.page + (event.key === Qt.Key_PageDown ? 1 : n - 1)) % n; event.accepted = true; return }
                    if (by !== 0) { if (on) view.walk(by); else nav.step(by); event.accepted = true; return }
                    if (!on && (event.key === Qt.Key_Right || goes)) { if (!nav.into()) enter(); event.accepted = true; return }
                    if (!on && event.key === Qt.Key_Left) { nav.out(); event.accepted = true; return }
                    if (on && (event.key === Qt.Key_Left || event.key === Qt.Key_Right)) { on.act(event.key === Qt.Key_Right ? 1 : -1); event.accepted = true; return }
                    if (on && goes) { on.act(0); event.accepted = true; return }
                    const plain = !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))
                    if ((event.key === Qt.Key_K && (event.modifiers & Qt.ControlModifier)) || (event.key === Qt.Key_F && (event.modifiers & Qt.ControlModifier)) || event.key === Qt.Key_Slash) {
                        searchIn.forceActiveFocus(); event.accepted = true
                    } else if (plain && event.text.length === 1 && event.text >= " ") {
                        searchIn.forceActiveFocus(); searchIn.text = event.text; searchIn.cursorPosition = 1; event.accepted = true
                    }
                }

                // the page's ground: a thicker shade than the sidebar's, as in Orbit
                Rectangle { x: nav.x + nav.width; width: parent.width - x; height: parent.height; color: BarStyle.pageVeil; topRightRadius: sheet.r; bottomRightRadius: sheet.r }

                // ---- Sidebar
                Rectangle {
                    id: nav
                    x: 4; y: 8
                    width: Math.min(284, Math.round(view.width * 0.33)); height: parent.height - 16
                    color: "transparent"
                    // every icon stands on the first line, every word starts on the second
                    readonly property int iconLine: 35
                    readonly property int textLine: 64

                    Item {
                        id: who
                        y: 14; width: parent.width; height: 42
                        LockAvatar { x: nav.iconLine - 21; size: 42 }
                        Column {
                            x: nav.textLine; anchors.verticalCenter: parent.verticalCenter
                            BarText { text: Config.options?.account?.name || SystemInfo.displayName; font.pixelSize: BarStyle.px(16); font.weight: Font.DemiBold }
                            BarText { text: Profiles.active !== "" ? Profiles.active : "Settings"; font.pixelSize: BarStyle.px(13); color: BarStyle.subtext }
                        }
                        PanelButton { anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter } tone: "plain"; size: 34; radius: 17; iconSize: 19; icon: "close"; tip: "Close"; onTapped: root.open = false }
                    }
                    Rectangle {
                        id: searchBox
                        x: 12; y: 72; width: nav.width - 24; height: 40; radius: Math.min(BarStyle.radiusMedium, 16)
                        color: searchIn.activeFocus ? BarStyle.cardHigh : BarStyle.card
                        BarIcon { x: nav.iconLine - parent.x - 9; anchors.verticalCenter: parent.verticalCenter; name: "search"; size: 18; color: BarStyle.subtext }
                        TextInput {
                            id: searchIn
                            x: nav.textLine - parent.x; width: parent.width - x - 14; anchors.verticalCenter: parent.verticalCenter
                            color: BarStyle.text; font.pixelSize: BarStyle.px(15); font.family: Appearance.font.family.expressive; clip: true
                            renderType: Text.NativeRendering
                            onTextChanged: view.query = text
                            Keys.onEscapePressed: { if (text.length > 0) text = ""; else root.open = false }
                            Keys.onDownPressed: view.picked = Math.min(view.results.length - 1, view.picked + 1)
                            Keys.onUpPressed: view.picked = Math.max(0, view.picked - 1)
                            Keys.onReturnPressed: if (view.results.length > 0) view.jump(view.results[view.picked])
                            Keys.onEnterPressed: if (view.results.length > 0) view.jump(view.results[view.picked])
                        }
                        BarText { x: nav.textLine - parent.x; anchors.verticalCenter: parent.verticalCenter; visible: searchIn.text.length === 0; text: "Search settings"; font.pixelSize: BarStyle.px(15); color: BarStyle.subtext }
                    }

                    // headings with their pages under them; only the open heading shows its pages
                    readonly property var entries: {
                        const out = []
                        book.heads.forEach(h => {
                            const first = root.pages.findIndex(p => p.head === h.name), own = root.pages.filter(p => p.head === h.name).length
                            out.push({ head: h.name, name: h.name, icon: h.icon, page: own === 1 ? first : -1, sub: false })
                            if (own > 1) root.pages.forEach((p, i) => { if (p.head === h.name) out.push({ head: h.name, name: p.name, icon: "", page: i, sub: true }) })
                        })
                        return out
                    }
                    function shown(i: int): bool { return !entries[i].sub || entries[i].head === root.heading }
                    readonly property var tops: { const m = []; let y = 0; entries.forEach((e, i) => { m.push(y); if (shown(i)) y += e.sub ? 40 : 50 }); m.push(y); return m }
                    // where the page that is open sits: its own line, or its heading while that is folded
                    readonly property int here: { const i = entries.findIndex(e => e.page === root.page); return shown(i) ? i : entries.findIndex(e => !e.sub && e.head === entries[i].head) }
                    property int cursor: -1                 // the line the keyboard is on; -1 while the mouse is used
                    Connections { target: root; function onPageChanged() { if (nav.cursor >= 0 && nav.entries[nav.cursor].page !== root.page) nav.cursor = -1 } }
                    // going to a heading with pages opens it (and closes it again); everything else is a page
                    function press(i: int): void {
                        const e = entries[i]
                        if (e.page >= 0) { root.page = e.page; return }
                        if (root.heading === e.head) root.heading = ""
                        else { root.page = root.pages.findIndex(p => p.head === e.head); root.heading = e.head }
                    }
                    function step(by: int): void {
                        let i = cursor < 0 ? here : cursor
                        do i += by; while (i >= 0 && i < entries.length && !shown(i))
                        if (i < 0 || i >= entries.length) return
                        cursor = i
                        if (entries[i].page >= 0) root.page = entries[i].page
                        navFlick.contentY = Math.max(0, Math.min(tops[i] - 60, navFlick.contentHeight - navFlick.height))
                    }
                    // Right opens a heading, then goes into the page; Left goes back to the heading and closes it
                    function into(): bool {
                        const i = cursor < 0 ? here : cursor, e = entries[i]
                        if (e.page >= 0) return false
                        if (root.heading !== e.head) press(i)
                        cursor = here; return true
                    }
                    function out(): void {
                        const e = entries[cursor < 0 ? here : cursor], h = entries.findIndex(x => !x.sub && x.head === e.head)
                        cursor = h; if (entries[h].page < 0) root.heading = ""
                    }
                    Flickable {
                        id: navFlick
                        function follow(): void { const t = nav.tops[nav.here]; if (t < contentY) contentY = Math.max(0, t - 50); else if (t + 50 > contentY + height) contentY = Math.max(0, Math.min(contentHeight - height, t + 64 - height)) }
                        Connections { target: root; function onPageChanged() { Qt.callLater(navFlick.follow) } }
                        Behavior on contentY { enabled: !navFlick.moving; NumberAnimation { duration: BarStyle.motionFast; easing.type: Easing.OutCubic } }
                        x: 0; y: 124; width: nav.width; height: nav.height - 128
                        contentHeight: navBody.height + 6
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds
                        Item {
                            id: navBody
                            x: 12; width: nav.width - 24
                            height: nav.tops[nav.entries.length]
                            // the mark runs to the page you pick like a drop: its front edge ahead, its tail behind
                            Rectangle {
                                id: mark
                                readonly property real goal: nav.tops[nav.here]
                                readonly property real tall: nav.entries[nav.here].sub ? 38 : 46
                                property bool down: true
                                property real a: 0
                                property real b: 40
                                function run(): void { down = goal > a; a = goal; b = goal + tall }
                                onGoalChanged: run()
                                onTallChanged: run()
                                Component.onCompleted: run()
                                Behavior on a { NumberAnimation { duration: BarStyle.ms(mark.down ? 220 : 130); easing.type: mark.down ? BarStyle.settle : Easing.OutCubic; easing.overshoot: 0.6 } }
                                Behavior on b { NumberAnimation { duration: BarStyle.ms(mark.down ? 130 : 220); easing.type: mark.down ? Easing.OutCubic : BarStyle.settle; easing.overshoot: 0.6 } }
                                y: Math.min(a, b - 12); height: Math.max(12, b - a); width: parent.width; radius: Math.min(BarStyle.radiusMedium, 16)
                                color: BarStyle.picked
                            }
                            Repeater {
                                model: nav.entries
                                delegate: Item {
                                    id: ent
                                    required property var modelData
                                    required property int index
                                    readonly property bool sub: modelData.sub
                                    readonly property bool folds: modelData.page < 0
                                    readonly property bool there: nav.shown(index)
                                    readonly property bool on: nav.here === index
                                    y: nav.tops[index]; width: navBody.width; height: sub ? 38 : 46
                                    opacity: there ? 1 : 0; visible: opacity > 0; enabled: there
                                    Behavior on y { NumberAnimation { duration: BarStyle.ms(200); easing.type: Easing.OutCubic } }
                                    Behavior on opacity { NumberAnimation { duration: BarStyle.ms(140) } }
                                    Rectangle { visible: !ent.on && (navHover.hovered || nav.cursor === ent.index); anchors.fill: parent; radius: Math.min(BarStyle.radiusMedium, 16); color: BarStyle.hoverFill; z: -1 }
                                    Rectangle { visible: nav.cursor === ent.index; anchors.fill: parent; radius: Math.min(BarStyle.radiusMedium, 16); color: "transparent"; border.width: 2; border.color: BarStyle.accent }
                                    // the line the pages of a heading hang from
                                    Rectangle { visible: ent.sub && !ent.on; x: nav.iconLine - navBody.x - 1; y: -2; width: 2; height: 40; color: BarStyle.cardHigh }
                                    BarIcon { visible: !ent.sub; x: nav.iconLine - navBody.x - 9; anchors.verticalCenter: parent.verticalCenter; name: ent.modelData.icon; size: 20; fill: ent.on ? 1 : 0; color: ent.on ? BarStyle.text : BarStyle.subtext }
                                    BarText { x: nav.textLine - navBody.x; width: parent.width - x - (ent.folds ? 30 : 8); elide: Text.ElideRight; anchors.verticalCenter: parent.verticalCenter; text: ent.modelData.name; font.pixelSize: BarStyle.px(ent.sub ? 15 : 16); font.weight: ent.on ? Font.DemiBold : Font.Medium; color: ent.on ? BarStyle.text : ent.sub ? BarStyle.subtext : BarStyle.text }
                                    BarIcon { visible: ent.folds; anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter } name: "chevron_right"; size: 18; color: ent.on ? BarStyle.text : BarStyle.faint
                                        rotation: root.heading === ent.modelData.head ? 90 : 0; Behavior on rotation { NumberAnimation { duration: BarStyle.motionFast } } }
                                    HoverHandler { id: navHover; cursorShape: Qt.PointingHandCursor }
                                    TapHandler { onTapped: { searchIn.text = ""; nav.cursor = -1; view.focusId = ""; nav.press(ent.index); view.forceActiveFocus() } }
                                }
                            }
                        }
                    }
                }

                // ---- Pages: each is built the first time it is shown and then kept, so switching is instant
                Item {
                    id: host
                    x: nav.x + nav.width; y: head.height; width: parent.width - x; height: parent.height - y; visible: !view.searching && !view.picking
                    clip: true
                    // a page comes in from the side you moved towards
                    property int was: root.page
                    property real slide: 0
                    Connections { target: root; function onPageChanged() { host.slide = root.page > host.was ? 28 : -28; host.was = root.page; slideIn.restart() } }
                    NumberAnimation { id: slideIn; target: host; property: "slide"; to: 0; duration: BarStyle.ms(170); easing.type: BarStyle.settle; easing.overshoot: BarStyle.give }
                    Repeater {
                        model: root.pages.length
                        delegate: Loader {
                            id: pageLoader
                            required property int index
                            property bool seen: root.page === index
                            onSeenChanged: if (seen) active = true
                            width: host.width; height: host.height
                            y: host.slide; opacity: 1 - Math.min(1, Math.abs(host.slide) / 34)
                            active: false
                            visible: root.page === index
                            Component.onCompleted: if (seen) active = true
                            sourceComponent: pageComp
                        }
                    }
                    Component {
                        id: pageComp
                        Flickable {
                            id: flick
                            readonly property int pageIndex: parent ? parent.index : 0
                            readonly property var pg: root.pages[pageIndex]
                            readonly property var home: view
                            anchors.fill: parent
                            contentHeight: body.height + 44
                            clip: true
                            boundsBehavior: Flickable.StopAtBounds
                            Component.onCompleted: view.flicks[pageIndex] = flick

                            Column {
                                id: body
                                x: Math.round((flick.width - width) / 2); y: 14; width: Math.min(head.most, flick.width - 40); spacing: 26
                                Repeater {
                                    model: flick.pg.groups.map((g, i) => ({ g: g, i: i }))
                                    delegate: SettingsCard {
                                        id: card
                                        required property var modelData
                                        title: modelData.g.title
                                        Repeater {
                                            id: rowRep
                                            model: card.modelData.g.rows
                                            delegate: SettingsItem { app: root; view: flick.home; pageIndex: flick.pageIndex; groupIndex: card.modelData.i; count: rowRep.count }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // ---- Head: the name of the page stays, what is under it goes out below
                Item {
                    id: head
                    readonly property int most: 860                 // no page is wider than this
                    readonly property var pg: root.pages[root.page]
                    readonly property bool named: pg.name !== "Home"
                    readonly property real gone: view.flicks[root.page]?.contentY ?? 0
                    property bool confirm: false
                    readonly property bool canReset: view.resettable.length > 0
                    x: nav.x + nav.width; width: parent.width - x; height: named ? 92 : 0
                    visible: named && !view.searching && !view.picking
                    Connections { target: root; function onPageChanged() { head.confirm = false } }
                    Timer { interval: 4000; running: head.confirm; onTriggered: head.confirm = false }
                    Item {
                        anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; bottom: parent.bottom } width: Math.min(head.most, parent.width - 40)
                        Column {
                            x: 4; y: 18; width: parent.width - buttons.width - 20
                            BarText { width: parent.width; elide: Text.ElideRight; text: head.pg.name; font.family: BarStyle.displayFont; font.pixelSize: BarStyle.px(32); font.weight: Font.Bold }
                            BarText { width: parent.width; elide: Text.ElideRight; text: head.confirm ? "Put everything on this page back to how it came?" : head.pg.blurb || (head.pg.head !== head.pg.name ? head.pg.head : "Messages, pop-ups and sounds"); font.pixelSize: BarStyle.px(15); color: head.confirm ? BarStyle.text : BarStyle.subtext }
                        }
                        Row {
                            id: buttons
                            anchors { right: parent.right; rightMargin: 4 } y: 24; spacing: 8
                            BarButton {
                                id: cancelBtn
                                visible: head.confirm
                                tone: "tonal"; width: 86; height: 36; radius: BarStyle.radiusMedium
                                onTapped: head.confirm = false
                                BarText { anchors.centerIn: parent; text: "Cancel"; font.pixelSize: BarStyle.px(14); color: cancelBtn.ink }
                            }
                            BarButton {
                                id: resetBtn
                                visible: head.canReset
                                tone: head.confirm ? "filled" : "tonal"; width: head.confirm ? 86 : 128; height: 36; radius: BarStyle.radiusMedium
                                onTapped: { if (head.confirm) { view.resetPage(); head.confirm = false } else head.confirm = true }
                                Row {
                                    anchors.centerIn: parent; spacing: 6
                                    BarIcon { anchors.verticalCenter: parent.verticalCenter; visible: !head.confirm; name: "restart_alt"; size: 18; color: resetBtn.ink }
                                    BarText { anchors.verticalCenter: parent.verticalCenter; text: head.confirm ? "Reset" : "Reset page"; font.pixelSize: BarStyle.px(14); font.weight: Font.Medium; color: resetBtn.ink }
                                }
                            }
                        }
                    }
                }
                Loader {
                    z: 5; x: nav.x + nav.width; width: parent.width - x; height: parent.height
                    active: view.picking
                    sourceComponent: PicturePicker { onDone: { view.picking = false; view.forceActiveFocus() } }
                }
                Connections { target: root; function onPageChanged() { view.picking = false } }

                // ---- Search results, over the page
                Rectangle {
                    x: nav.x + nav.width; width: parent.width - x; height: parent.height
                    visible: view.searching; color: "transparent"
                    BarText {
                        visible: view.results.length === 0
                        x: 32; y: 40; text: "Nothing matches \"" + view.query.trim() + "\""; color: BarStyle.subtext
                    }
                    Flickable {
                        anchors { top: parent.top; bottom: parent.bottom; margins: 20; horizontalCenter: parent.horizontalCenter } width: Math.min(head.most, parent.width - 40)
                        contentHeight: resCol.height
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds
                        Column {
                            id: resCol
                            width: parent.width; spacing: 2
                            Repeater {
                                model: view.results
                                delegate: Item {
                                    id: res
                                    required property var modelData
                                    required property int index
                                    width: resCol.width; height: 58
                                    readonly property bool sel: view.picked === index
                                    Rectangle { anchors.fill: parent; radius: BarStyle.radiusSmall; color: res.sel ? BarStyle.picked : resHov.hovered ? BarStyle.hoverFill : "transparent" }
                                    Rectangle {
                                        x: 10; anchors.verticalCenter: parent.verticalCenter; width: 38; height: 38; radius: BarStyle.radiusSmall
                                        color: BarStyle.cardHigh
                                        BarIcon { anchors.centerIn: parent; name: root.pages[res.modelData.page]?.icon ?? "settings"; size: 20; color: res.sel ? BarStyle.text : BarStyle.subtext }
                                    }
                                    Column {
                                        x: 60; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 76; spacing: 1
                                        BarText { width: parent.width; elide: Text.ElideRight; textFormat: Text.StyledText; text: Search.mark(res.modelData.label, view.query, String(BarStyle.accent)); font.weight: Font.DemiBold; color: BarStyle.text }
                                        BarText { width: parent.width; elide: Text.ElideRight; font.pixelSize: BarStyle.px(12); color: BarStyle.subtext
                                            text: res.modelData.pageName + (res.modelData.group ? "  ›  " + res.modelData.group : "") }
                                    }
                                    HoverHandler { id: resHov; cursorShape: Qt.PointingHandCursor; onHoveredChanged: if (hovered) view.picked = res.index }
                                    TapHandler { onTapped: view.jump(res.modelData) }
                                }
                            }
                        }
                    }
                }
            }
            }
        }
    }
}
