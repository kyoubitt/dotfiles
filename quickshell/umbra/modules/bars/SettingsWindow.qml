pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import qs
import qs.modules.common
import qs.modules.lockScreen
import qs.modules.settings
import qs.services
import "../settings/SettingsSearch.js" as Search

// The shell's settings: seven pages down the left, cards of rows on the right, the rarer ones folded under More. What is on
// the pages is in SettingsPages, how a row looks and works in SettingsItem. Keys: Tab changes the page, up and down pick a
// row, left, right and Enter change it, and typing searches. Layout after ilyamiro's settings window (umbra,
// AGPL-3.0: sidebar, grouped rows, search that jumps to the row) and iNiR's (page header, search scoring).
// `ipc call settings toggle|open|close|page <name>`.
Scope {
    id: root
    readonly property string theme: Themes.current      // kept awake: it passes a picked accent on to the apps

    property bool open: false
    property int page: 0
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
    onOpenChanged: { GlobalStates.settingsOpen = root.open; if (root.open) { root.rebinding = ""; NiriBinds.reload(); tzProc.running = true } }
    Connections { target: GlobalStates; function onSettingsOpenChanged() { root.open = GlobalStates.settingsOpen } }

    function show(name: string): void { const i = book.find(name); if (i >= 0) { root.page = i; root.open = true } }
    Connections { target: BarState; function onSettingsPage(name) { root.show(name) } }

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

    LazyLoader {
        active: root.open
        component: FloatingWindow {
            id: win
            title: "umbra-settings"
            implicitWidth: 940
            implicitHeight: 640
            color: Qt.alpha(BarStyle.surface, Math.max(0.84, BarStyle.glassTint))
            visible: true
            onVisibleChanged: if (!visible) root.open = false

            Keys.onEscapePressed: root.open = false

            Item {
                id: view
                objectName: "settingsView"
                anchors.fill: parent
                focus: true

                property string query: ""
                property string highlightId: ""
                property var rows: ({})                // rowId -> the row, for jumping to it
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
                    const at = /g(\d+)r/.exec(e.id)
                    if (at && root.pages[e.page].groups[at[1]]?.kind === "more") Qt.callLater(() => { if (view.flicks[e.page]) view.flicks[e.page].more = true })
                    jumpTimer.restart()
                }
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
                    if (event.key === Qt.Key_Down || event.key === Qt.Key_Up) { view.walk(event.key === Qt.Key_Down ? 1 : -1); event.accepted = true; return }
                    if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) { const n = root.pages.length; root.page = (root.page + (event.key === Qt.Key_Tab ? 1 : n - 1)) % n; event.accepted = true; return }
                    if (on && (event.key === Qt.Key_Left || event.key === Qt.Key_Right)) { on.act(event.key === Qt.Key_Right ? 1 : -1); event.accepted = true; return }
                    if (on && [Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space].includes(event.key)) { on.act(0); event.accepted = true; return }
                    const plain = !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))
                    if ((event.key === Qt.Key_K && (event.modifiers & Qt.ControlModifier)) || (event.key === Qt.Key_F && (event.modifiers & Qt.ControlModifier)) || event.key === Qt.Key_Slash) {
                        searchIn.forceActiveFocus(); event.accepted = true
                    } else if (plain && event.text.length === 1 && event.text >= " ") {
                        searchIn.forceActiveFocus(); searchIn.text = event.text; searchIn.cursorPosition = 1; event.accepted = true
                    }
                }

                // ---- Sidebar
                Rectangle {
                    id: nav
                    // a pane of its own
                    x: 10; y: 10
                    width: 222; height: parent.height - 20; radius: BarStyle.radiusLarge
                    color: BarStyle.card
                    // every icon stands on the first line, every word starts on the second
                    readonly property int iconLine: 35
                    readonly property int textLine: 64

                    Item {
                        id: who
                        y: 16; width: parent.width; height: 38
                        LockAvatar { x: nav.iconLine - 19; size: 38 }
                        Column {
                            x: nav.textLine; anchors.verticalCenter: parent.verticalCenter
                            BarText { text: Config.options?.account?.name || SystemInfo.displayName; font.pixelSize: BarStyle.px(14); font.weight: Font.DemiBold }
                            BarText { text: Profiles.active !== "" ? Profiles.active : "Settings"; font.pixelSize: BarStyle.px(11); color: BarStyle.subtext }
                        }
                    }
                    Rectangle {
                        id: searchBox
                        x: 12; y: 68; width: nav.width - 24; height: 34; radius: 17
                        color: BarStyle.card; border.width: 1; border.color: searchIn.activeFocus ? BarStyle.accent : BarStyle.edge
                        BarIcon { x: nav.iconLine - parent.x - 9; anchors.verticalCenter: parent.verticalCenter; name: "search"; size: 18; color: BarStyle.subtext }
                        TextInput {
                            id: searchIn
                            x: nav.textLine - parent.x; width: parent.width - x - 14; anchors.verticalCenter: parent.verticalCenter
                            color: BarStyle.text; font.pixelSize: BarStyle.fontSize; font.family: Appearance.font.family.expressive; clip: true
                            renderType: Text.NativeRendering
                            onTextChanged: view.query = text
                            Keys.onEscapePressed: { if (text.length > 0) text = ""; else root.open = false }
                            Keys.onDownPressed: view.picked = Math.min(view.results.length - 1, view.picked + 1)
                            Keys.onUpPressed: view.picked = Math.max(0, view.picked - 1)
                            Keys.onReturnPressed: if (view.results.length > 0) view.jump(view.results[view.picked])
                            Keys.onEnterPressed: if (view.results.length > 0) view.jump(view.results[view.picked])
                        }
                        BarText { x: nav.textLine - parent.x; anchors.verticalCenter: parent.verticalCenter; visible: searchIn.text.length === 0; text: "Search settings"; color: BarStyle.subtext }
                    }

                    // heading rows and page rows with their y worked out once, so the pill can slide between them
                    readonly property var entries: {
                        const out = []
                        let y = 0
                        for (let i = 0; i < root.pages.length; i++) {
                            out.push({ page: i, y: y }); y += 44
                        }
                        return out
                    }
                    readonly property var pageY: { const m = []; for (const e of entries) if (e.page !== undefined) m[e.page] = e.y; return m }
                    Flickable {
                        x: 0; y: 112; width: nav.width; height: nav.height - 122
                        contentHeight: navBody.height + 12
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds
                        Item {
                            id: navBody
                            x: 12; width: nav.width - 24
                            height: nav.entries[nav.entries.length - 1].y + 40
                            // the mark runs to the page you pick like a drop: its front edge ahead, its tail behind
                            Rectangle {
                                id: mark
                                readonly property real goal: nav.pageY[root.page] ?? 0
                                property bool down: true
                                property real a: 0
                                property real b: 40
                                onGoalChanged: { down = goal > a; a = goal; b = goal + 40 }
                                Component.onCompleted: { a = goal; b = goal + 40 }
                                Behavior on a { NumberAnimation { duration: BarStyle.ms(mark.down ? 220 : 130); easing.type: mark.down ? BarStyle.settle : Easing.OutCubic; easing.overshoot: 0.6 } }
                                Behavior on b { NumberAnimation { duration: BarStyle.ms(mark.down ? 130 : 220); easing.type: mark.down ? Easing.OutCubic : BarStyle.settle; easing.overshoot: 0.6 } }
                                y: Math.min(a, b - 12); height: Math.max(12, b - a); width: parent.width; radius: Math.min(BarStyle.radiusMedium, 16)
                                color: BarStyle.accent
                            }
                            Repeater {
                                model: nav.entries
                                delegate: Item {
                                    id: ent
                                    required property var modelData
                                    readonly property bool isPage: modelData.page !== undefined
                                    readonly property bool on: isPage && root.page === modelData.page
                                    y: modelData.y; width: navBody.width; height: isPage ? 40 : 24
                                    BarText {
                                        visible: !ent.isPage
                                        x: 14; y: 6; text: String(ent.modelData.heading ?? "")
                                        font.pixelSize: BarStyle.px(11); color: BarStyle.faint
                                    }
                                    Item {
                                        visible: ent.isPage
                                        anchors.fill: parent
                                        BarIcon { x: nav.iconLine - navBody.x - 9; anchors.verticalCenter: parent.verticalCenter; name: ent.isPage ? root.pages[ent.modelData.page].icon : ""; size: 18; fill: ent.on ? 1 : 0; color: ent.on ? BarStyle.onAccent : BarStyle.subtext }
                                        BarText { x: nav.textLine - navBody.x; anchors.verticalCenter: parent.verticalCenter; text: ent.isPage ? root.pages[ent.modelData.page].name : ""; font.weight: ent.on ? Font.DemiBold : Font.Medium; color: ent.on ? BarStyle.onAccent : BarStyle.text }
                                    }
                                    HoverHandler { id: navHover; enabled: ent.isPage; cursorShape: Qt.PointingHandCursor }
                                    Rectangle { visible: ent.isPage && !ent.on && navHover.hovered; anchors.fill: parent; radius: BarStyle.radiusMedium; color: BarStyle.hoverFill; z: -1 }
                                    TapHandler { enabled: ent.isPage; onTapped: { searchIn.text = ""; root.page = ent.modelData.page; view.forceActiveFocus() } }
                                }
                            }
                        }
                    }
                }

                // ---- Pages: each is built the first time it is shown and then kept, so switching is instant
                Item {
                    id: host
                    x: nav.x + nav.width; width: parent.width - x; height: parent.height - footer.height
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
                            property bool more: false
                            anchors.fill: parent
                            contentHeight: body.height + 80
                            clip: true
                            boundsBehavior: Flickable.StopAtBounds
                            Component.onCompleted: view.flicks[pageIndex] = flick

                            Column {
                                id: body
                                x: 28; y: 24; width: flick.width - 56; spacing: 14
                                Column {
                                    x: 4; spacing: 0; bottomPadding: 4
                                    BarText { text: flick.pg.name; font.pixelSize: BarStyle.px(22); font.weight: Font.Bold }
                                    BarText { visible: text !== ""; text: flick.pg.blurb; color: BarStyle.subtext }
                                }
                                component Groups: Repeater {
                                    id: some
                                    required property string kind
                                    property bool on: true
                                    model: on ? flick.pg.groups.map((g, i) => ({ g: g, i: i })).filter(x => x.g.kind === some.kind) : []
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
                                Groups { kind: "" }
                                BarButton {
                                    id: moreBtn
                                    visible: flick.pg.groups.some(g => g.kind === "more")
                                    tone: "plain"; width: moreRow.width + 28; height: 38; radius: 19
                                    onTapped: flick.more = !flick.more
                                    Row {
                                        id: moreRow
                                        x: 12; anchors.verticalCenter: parent.verticalCenter; spacing: 6
                                        BarIcon { anchors.verticalCenter: parent.verticalCenter; name: "chevron_right"; size: 20; rotation: flick.more ? 90 : 0; color: BarStyle.subtext; Behavior on rotation { NumberAnimation { duration: BarStyle.motionFast } } }
                                        BarText { anchors.verticalCenter: parent.verticalCenter; text: flick.more ? "Less" : "More"; font.weight: Font.DemiBold }
                                    }
                                }
                                Groups { kind: "more"; on: flick.more }
                                Groups { kind: "tail" }
                            }
                        }
                    }
                }

                // ---- Footer, pinned: Reset page (asks first)
                Rectangle {
                    id: footer
                    x: nav.x + nav.width; y: parent.height - height; width: parent.width - x; height: 50
                    color: "transparent"
                    property bool confirm: false
                    readonly property bool canReset: view.resettable.length > 0
                    Connections { target: root; function onPageChanged() { footer.confirm = false } }
                    Timer { interval: 4000; running: footer.confirm; onTriggered: footer.confirm = false }
                    BarText { visible: footer.confirm; x: 32; anchors.verticalCenter: parent.verticalCenter
                        text: "Put everything on this page back to its default?"; color: BarStyle.text }
                    Row {
                        anchors { right: parent.right; rightMargin: 32; verticalCenter: parent.verticalCenter }
                        spacing: 8
                        BarButton {
                            id: cancelBtn
                            visible: footer.confirm
                            tone: "outlined"; width: 76; height: 34; radius: BarStyle.radiusSmall
                            onTapped: footer.confirm = false
                            BarText { anchors.centerIn: parent; text: "Cancel"; font.pixelSize: BarStyle.px(12); color: cancelBtn.ink }
                        }
                        BarButton {
                            id: resetBtn
                            visible: footer.canReset
                            tone: footer.confirm ? "filled" : "outlined"; width: footer.confirm ? 76 : 110; height: 34; radius: BarStyle.radiusSmall
                            onTapped: { if (footer.confirm) { view.resetPage(); footer.confirm = false } else footer.confirm = true }
                            Row {
                                anchors.centerIn: parent; spacing: 6
                                BarIcon { anchors.verticalCenter: parent.verticalCenter; visible: !footer.confirm; name: "restart_alt"; size: 16; color: resetBtn.ink }
                                BarText { anchors.verticalCenter: parent.verticalCenter; text: footer.confirm ? "Reset" : "Reset page"; font.pixelSize: BarStyle.px(12); font.weight: Font.Medium; color: resetBtn.ink }
                            }
                        }
                    }
                }

                // ---- Search results, over the page
                Rectangle {
                    x: nav.x + nav.width; width: parent.width - x; height: parent.height - footer.height
                    visible: view.searching; radius: BarStyle.radiusLarge
                    color: BarStyle.surface
                    BarText {
                        visible: view.results.length === 0
                        x: 32; y: 40; text: "Nothing matches \"" + view.query.trim() + "\""; color: BarStyle.subtext
                    }
                    Flickable {
                        anchors { fill: parent; margins: 20 }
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
                                    Rectangle { anchors.fill: parent; radius: BarStyle.radiusSmall; color: res.sel ? BarStyle.accent : (resHov.hovered ? BarStyle.plateHover : "transparent") }
                                    Rectangle {
                                        x: 10; anchors.verticalCenter: parent.verticalCenter; width: 38; height: 38; radius: BarStyle.radiusSmall
                                        color: res.sel ? BarStyle.accent : BarStyle.cardHigh
                                        BarIcon { anchors.centerIn: parent; name: root.pages[res.modelData.page]?.icon ?? "settings"; size: 20; color: res.sel ? BarStyle.onAccent : BarStyle.subtext }
                                    }
                                    Column {
                                        x: 60; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 76; spacing: 1
                                        BarText { width: parent.width; elide: Text.ElideRight; textFormat: Text.StyledText; text: Search.mark(res.modelData.label, view.query, String(res.sel ? BarStyle.onAccent : BarStyle.accent)); font.weight: Font.DemiBold; color: res.sel ? BarStyle.onAccentContainer : BarStyle.text }
                                        BarText { width: parent.width; elide: Text.ElideRight; font.pixelSize: BarStyle.px(12); color: res.sel ? BarStyle.onAccent : BarStyle.subtext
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
