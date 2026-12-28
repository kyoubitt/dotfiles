pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs
import qs.services
import qs.modules.common

// Two slide-in panels. Left: the quick panel (toggles, sliders, player, tasks, stats).
// Right: the tools (timer, calculator, converter, notes) and the translator.
// Open from the bar buttons or with `ipc call sidebars toggle left|right`: that pins the panel
// (click outside or Escape closes it). Resting the pointer on a screen edge only peeks: no click
// catcher, the panel leaves with the pointer, and touching anything inside pins it.
Scope {
    id: root

    readonly property var options: Config.options?.bars?.sidebars ?? ({})
    // The movable sections under the fixed part of the quick panel, in the saved order.
    readonly property var leftNames: ["clipboard", "shots", "notifrules", "battery", "tasks"]
    readonly property var leftOrder: {
        const saved = Config.options?.bars?.sidebars?.leftOrder ?? []
        return saved.filter(n => root.leftNames.includes(n)).concat(root.leftNames.filter(n => !saved.includes(n)))
    }
    readonly property bool edgeHover: options.edgeHover ?? true
    readonly property string edgeSide: options.edgeSide ?? "both"

    // Everything tucks away when the overview opens or the screen locks.
    readonly property bool overview: NiriService.inOverview
    readonly property bool locked: GlobalStates.screenLocked
    onOverviewChanged: if (overview) BarState.closeAll()
    onLockedChanged: if (locked) BarState.closeAll()

    // After a panel closes, the edge strips stay quiet for a moment, so a pointer still resting
    // on the edge does not reopen it straight away.
    property bool cooling: false
    Connections {
        target: BarState
        function onSidebarChanged(): void { if (BarState.sidebar === "") { root.cooling = true; cool.restart() } }
    }
    Timer { id: cool; interval: 600; onTriggered: root.cooling = false }

    IpcHandler {
        target: "sidebars"
        function toggle(side: string): void { BarState.toggleSidebar(side === "right" ? "right" : "left") }
        function close(): void { BarState.closeAll() }
    }
    IpcHandler {
        target: "clipboard"
        function toggle(): void { BarState.toggleClipboard() }
        function open(): void { BarState.openClipboard() }
        function close(): void { BarState.closeAll() }
    }

    // ---- Screen-edge triggers: a thin strip that opens the panel once the pointer rests on it.
    Variants {
        model: Quickshell.screens

        Scope {
            id: edges
            required property var modelData
            // Only a window as big as the whole output (a game, a fullscreen video) switches the edges off; a
            // maximised or wide tiled window does not.
            readonly property bool trulyFull: {
                const w = NiriService.activeWindow?.layout?.window_size
                return !!w && w[0] >= modelData.width - 2 && w[1] >= modelData.height - 2
            }
            readonly property bool usable: root.edgeHover && BarState.sidebar === "" && !root.cooling && !NiriService.inOverview
                && !GlobalStates.screenLocked && !edges.trulyFull

            // The left edge opens the panel only when no window is there to cover it (an empty workspace, or only
            // floating windows): niri does not say where tiles are, and with a window open the pointer lives at that
            // edge. The right edge always works, as in iNiR. The bar button, Mod+V and IPC open either panel anyway.
            function free(side: string): bool {
                if (side === "right") return true
                const ws = (NiriService.allWorkspaces ?? []).find(w => w.output === modelData.name && w.is_active)
                return !(NiriService.windows ?? []).some(w => w.workspace_id === ws?.id && !w.is_floating)
            }

            // An invisible zone on the middle of the edge (not the corners or a browser's scrollbar), as in iNiR:
            // nothing is drawn, the panel growing out of the edge is the feedback.
            component Strip: PanelWindow {
                id: strip
                required property string side
                screen: edges.modelData
                visible: edges.usable && edges.free(side) && (root.edgeSide === "both" || root.edgeSide === side)
                color: "transparent"
                exclusionMode: ExclusionMode.Ignore
                implicitWidth: 2
                implicitHeight: Math.round((screen?.height ?? 1080) * 0.6)
                anchors { top: true; left: side === "left"; right: side === "right" }
                margins.top: Math.round(((screen?.height ?? 1080) - implicitHeight) / 2)
                WlrLayershell.namespace: "quickshell:umbra-sidebar-edge"
                WlrLayershell.layer: WlrLayer.Top
                // Opens only for a pointer that moved onto the edge. A window sliding or closing under a
                // pointer that is just sitting there also "enters" the strip, and must not open the panel.
                property bool moved: false
                readonly property bool active: edgeArea.containsMouse && strip.moved
                MouseArea {
                    id: edgeArea
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.NoButton
                    onPositionChanged: strip.moved = true
                    onExited: strip.moved = false
                }
                Timer { interval: 90; running: strip.active && strip.visible; onTriggered: BarState.peek(strip.side) }
            }
            // A finger cannot rest on an edge: on a touchscreen a short strip in the middle of each side is swiped in from,
            // and one at the bottom brings up the apps. They are no wider than the gap round the windows.
            component Swipe: PanelWindow {
                id: swipe
                required property string from
                readonly property bool side: from !== "bottom"
                screen: edges.modelData
                visible: BarState.hasTouch && (root.options.touchEdges ?? true) && BarState.sidebar === "" && !NiriService.inOverview && !GlobalStates.screenLocked && !edges.trulyFull
                color: "transparent"
                exclusionMode: ExclusionMode.Ignore
                implicitWidth: side ? 8 : 360
                implicitHeight: side ? 320 : 8
                anchors { left: from === "left"; right: from === "right"; bottom: from === "bottom" }
                WlrLayershell.namespace: "quickshell:umbra-touch-edge"
                WlrLayershell.layer: WlrLayer.Top
                DragHandler {
                    target: null; acceptedDevices: PointerDevice.TouchScreen; dragThreshold: 14
                    property bool done: false
                    onActiveChanged: if (active) { done = false; BarState.touched() }
                    onActiveTranslationChanged: {
                        const t = activeTranslation
                        if (!active || done || (swipe.from === "left" ? t.x : swipe.from === "right" ? -t.x : -t.y) < 36) return
                        done = true
                        if (swipe.side) BarState.toggleSidebar(swipe.from); else GlobalStates.searchOpen = true
                    }
                }
            }
            Swipe { from: "left" }
            Swipe { from: "right" }
            Swipe { from: "bottom" }
            Strip { side: "left" }
            Strip { side: "right" }
        }
    }

    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: win
            required property var modelData
            // What is asked for (`wanted`) and what is on screen (`displaySide`, `on`) are kept apart, so going
            // from one side to the other slides the first panel out, then the second in, rather than the panel
            // flying across the screen with its content swapping under it.
            readonly property string wanted: BarState.sidebar
            property string displaySide: ""
            property bool on: false
            property bool swapping: false
            // the panel shows its sections, or the translator as a tab of its own; closing resets it
            property string tab: "main"
            Component.onCompleted: {
                const sb = Config.options?.bars?.sidebars
                if (sb && !sb.collapsedV2) { sb.expanded = ["timer"]; sb.collapsedV2 = true }
            }
            property string query: ""
            readonly property bool onRight: displaySide === "right"
            // How far the panel has grown out of its screen edge (iNiR's morph): 0 = a thin band on the edge, 1 = open.
            property real progress: 0
            onOnChanged: { progress = on ? 1 : 0; if (!on) { tab = "main"; query = "" } }
            Behavior on progress { NumberAnimation { id: slide; duration: win.on ? 260 : 120; easing.type: win.on ? Easing.OutExpo : Easing.InCubic } }
            Binding { target: BarState; property: "panelEnter"; value: win.progress }
            onWantedChanged: {
                if (wanted === "") { on = false; swapTimer.stop(); return }
                if (displaySide === "" || displaySide === wanted) { displaySide = wanted; on = true; return }
                on = false
                swapTimer.restart()
            }
            Timer {
                id: swapTimer
                interval: 60
                onTriggered: { win.swapping = true; win.displaySide = win.wanted; settle.start() }
            }
            Timer { id: settle; interval: 30; onTriggered: { win.swapping = false; win.on = win.wanted !== "" } }

            screen: modelData
            visible: !NiriService.inOverview && (wanted !== "" || on || win.progress > 0.001)
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            anchors { left: true; right: true; top: true; bottom: true }
            WlrLayershell.namespace: "quickshell:umbra-sidebar"
            WlrLayershell.layer: WlrLayer.Overlay
            // Pinned panels take the keyboard so Escape works at once; a peek never steals it.
            WlrLayershell.keyboardFocus: win.wanted === "" ? WlrKeyboardFocus.None : ((BarState.pinned || win.tab === "translate") ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.OnDemand)
            // Only a pinned panel catches clicks outside itself; a peek leaves the apps clickable.
            readonly property bool catching: win.wanted !== "" && BarState.pinned
            mask: Region { item: win.catching ? backdrop : panel; Region { item: hold } }

            // Starts below the bar, so the bar stays clickable while the panel is open.
            MouseArea { id: backdrop; y: BarStyle.barHeight; width: parent.width; height: parent.height - y; onClicked: BarState.closeAll() }
            Item { focus: true; Keys.onEscapePressed: BarState.closeAll() }

            Item {
                id: hold
                x: win.onRight ? panel.x : 0
                y: panel.y
                width: Math.max(0, win.onRight ? win.width - panel.x : panel.x + panel.width)
                height: panel.height
                HoverHandler { id: holdHover }
            }

            GlassSheet { id: glass; visible: panel.visible; edge: win.onRight ? "right" : "left"; x: panel.x; y: panel.y; width: panel.width; height: panel.height }
            BackgroundEffect.blurRegion: SheetBlur { sheet: glass }
            Item {
                id: panel
                readonly property int fullWidth: 384
                readonly property real screenW: win.screen?.width ?? 1920
                readonly property real p: win.progress
                visible: p > 0.001
                clip: true
                // Grows out of the screen edge, between the bar's corner tab and the bottom.
                width: Math.round(fullWidth * p)
                y: BarStyle.barHeight + 2 * BarStyle.flare + 4
                height: win.height - y - BarStyle.flare - 6
                x: win.onRight ? screenW - width : 0
                MouseArea { anchors.fill: parent }
                TouchSense {}
                // swipe it back to its edge
                DragHandler {
                    target: null; acceptedDevices: PointerDevice.TouchScreen; yAxis.enabled: false; dragThreshold: 24
                    onActiveChanged: if (!active && (win.onRight ? persistentTranslation.x : -persistentTranslation.x) > 60) BarState.closeAll(); else if (active) persistentTranslation = Qt.vector2d(0, 0)
                }

                // A panel opened by the screen edge leaves when the pointer does. The gap between the
                // panel and the screen edge counts as inside, or the panel would close under a pointer
                // still resting on the edge and the edge strip would open it again (a flicker).
                HoverHandler { id: panelHover }
                Timer { interval: 280; running: win.on && !BarState.pinned && !panelHover.hovered && !holdHover.hovered; onTriggered: BarState.closeAll() }

                // The content keeps its full size and is uncovered as the body grows, fading in from a third of the way.
                Item {
                    id: inner
                    width: panel.fullWidth
                    height: parent.height
                    x: win.onRight ? panel.width - panel.fullWidth : 0
                    opacity: Math.max(0, Math.min(1, (panel.p - 0.3) / 0.7))
                    scale: 0.97 + 0.03 * panel.p
                    transformOrigin: win.onRight ? Item.Right : Item.Left

                // The same header on both sides: picture and name on the quick panel, a glyph on the sections panel;
                // pin (keeps it open) and close on the right.
                PanelHeader {
                    id: head
                    x: 20; y: 14; width: parent.width - 40
                    avatar: !win.onRight
                    icon: "handyman"
                    title: win.onRight ? "Tools" : (Config.options?.account?.name || SystemInfo.displayName)
                    subtitle: win.onRight ? "Timer, notes and the translator" : ""
                    PanelButton { icon: "push_pin"; size: 36; toggled: BarState.pinned; tip: BarState.pinned ? "Pinned: stays until closed" : "Pin open"; onTapped: BarState.pinned = !BarState.pinned }
                    PanelButton { icon: "close"; size: 36; tip: "Close"; onTapped: BarState.closeAll() }
                }

                // Edit widgets: a slim button under the header
                BarButton {
                    id: editBtn
                    visible: win.onRight
                    x: 20; y: 74
                    tone: "tonal"
                    width: parent.width - 40; height: 36; radius: BarStyle.radiusSmall
                    onTapped: BarState.openBoard()
                    Row {
                        anchors.centerIn: parent; spacing: 8
                        BarIcon { anchors.verticalCenter: parent.verticalCenter; name: "widgets"; size: 16; fill: 1; color: BarStyle.accent }
                        BarText { anchors.verticalCenter: parent.verticalCenter; text: "Edit widgets"; font.pixelSize: BarStyle.px(13); font.weight: Font.DemiBold; color: editBtn.ink }
                    }
                }
                // Sections / Translate as one segmented control with a sliding highlight
                Rectangle {
                    id: tabs
                    visible: win.onRight
                    x: 20; y: 118
                    width: parent.width - 40; height: 36; radius: BarStyle.radiusSmall
                    color: BarStyle.card
                                        readonly property var items: [{ k: "main", t: "Sections", i: "widgets" }, { k: "translate", t: "Translate", i: "translate" }]
                    Rectangle {
                        y: 3; height: parent.height - 6; radius: BarStyle.radiusSmall - 2
                        width: (parent.width - 6) / 2
                        x: 3 + (win.tab === "translate" ? width : 0)
                        color: BarStyle.accent
                        Behavior on x { NumberAnimation { duration: BarStyle.motionNormal; easing.type: Easing.OutCubic } }
                    }
                    Repeater {
                        model: tabs.items
                        delegate: Item {
                            id: tb
                            required property var modelData
                            required property int index
                            x: 3 + index * (tabs.width - 6) / 2; y: 3
                            width: (tabs.width - 6) / 2; height: tabs.height - 6
                            readonly property bool on: win.tab === modelData.k
                            Row {
                                anchors.centerIn: parent; spacing: 6
                                BarIcon { anchors.verticalCenter: parent.verticalCenter; name: tb.modelData.i; size: 16; fill: tb.on ? 1 : 0; color: tb.on ? BarStyle.onAccent : BarStyle.subtext }
                                BarText { anchors.verticalCenter: parent.verticalCenter; text: tb.modelData.t; font.pixelSize: BarStyle.px(13); font.weight: Font.DemiBold; color: tb.on ? BarStyle.onAccent : BarStyle.subtext }
                            }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: win.tab = tb.modelData.k }
                        }
                    }
                }
                // search: filters the sections below; Enter opens the first match, "translate" jumps to the translator
                Rectangle {
                    id: searchBox
                    visible: win.onRight && win.tab === "main"
                    x: 20; y: 162
                    width: parent.width - 40; height: 38; radius: BarStyle.radiusSmall
                    color: BarStyle.card
                                        BarIcon { x: 14; anchors.verticalCenter: parent.verticalCenter; name: "search"; size: 18; color: BarStyle.subtext }
                    TextInput {
                        id: searchInput
                        x: 42; width: parent.width - 42 - 40; height: parent.height
                        verticalAlignment: TextInput.AlignVCenter
                        color: BarStyle.text; selectionColor: BarStyle.accent; selectedTextColor: BarStyle.onAccent
                        font.family: Appearance.font.family.expressive; font.pixelSize: BarStyle.px(13)
                        renderType: Text.NativeRendering
                        clip: true
                        text: win.query
                        onTextChanged: win.query = text
                        Keys.onEscapePressed: { text = ""; focus = false }
                        onAccepted: {
                            const q = text.trim().toLowerCase()
                            if (q.length > 0 && "translate translator language".includes(q)) { win.tab = "translate"; return }
                            const f = rightSections.firstMatch
                            if (f !== "" && !Config.options.bars.sidebars.expanded.includes(f)) Config.options.bars.sidebars.expanded = Config.options.bars.sidebars.expanded.concat([f])
                        }
                        BarText { visible: searchInput.text.length === 0; anchors.verticalCenter: parent.verticalCenter; text: "Search sections and tools"; font.pixelSize: BarStyle.px(13); color: BarStyle.subtext; opacity: 0.8 }
                    }
                    BarIcon {
                        visible: searchInput.text.length > 0
                        anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                        name: "close"; size: 16; color: BarStyle.subtext
                        MouseArea { anchors.fill: parent; anchors.margins: -8; cursorShape: Qt.PointingHandCursor; onClicked: searchInput.text = "" }
                    }
                }

                Translator {
                    visible: win.tab === "translate"
                    anchors.fill: parent
                    anchors.margins: 20
                    anchors.topMargin: 168
                    anchors.bottomMargin: 16
                }

                Flickable {
                    id: flick
                    visible: win.tab === "main"
                    anchors.fill: parent
                    anchors.margins: 20
                    anchors.topMargin: win.onRight ? 212 : 78
                    anchors.bottomMargin: 14
                    contentHeight: column.implicitHeight + 24
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    flickableDirection: Flickable.VerticalFlick

                    Column {
                        id: column
                        width: parent.width
                        spacing: 12

                        // ---- Left: quick panel
                        Column {
                            visible: !win.onRight
                            width: parent.width
                            spacing: 12
                            QuickHeader { width: parent.width }
                            QuickToggles { width: parent.width }
                            QuickSliders { width: parent.width; screen: win.screen }
                            QuickMedia { width: parent.width }
                            QuickRings { width: parent.width }
                            Component {
                                id: cClipboard
                                AccordionSection {
                                    width: stack.width
                                    name: "clipboard"; icon: "content_paste"; title: "Clipboard"
                                    summary: "Search, pin, images"
                                    ClipboardSection { width: parent.width }
                                }
                            }
                            Component {
                                id: cShots
                                AccordionSection {
                                    width: stack.width
                                    name: "shots"; icon: "screenshot_region"; title: "Screenshots"
                                    summary: "Latest shots"
                                    ScreenshotsSection { width: parent.width }
                                }
                            }
                            Component {
                                id: cRules
                                AccordionSection {
                                    width: stack.width
                                    name: "notifrules"; icon: "notifications_paused"; title: "Notification rules"
                                    summary: NotifRules.raw.length + " custom"
                                    NotifRulesSection { width: parent.width }
                                }
                            }
                            Component {
                                id: cBattery
                                AccordionSection {
                                    width: stack.width
                                    name: "battery"; icon: "battery_full"; title: "Battery"
                                    summary: Math.round(Battery.percentage * 100) + "%" + (Battery.isCharging ? "  ·  charging" : "")
                                    BatteryPopup { width: parent.width }
                                }
                            }
                            Component {
                                id: cTasks
                                AccordionSection {
                                    width: stack.width
                                    name: "tasks"; icon: "checklist"; title: "Tasks"
                                    summary: Todo.list.filter(t => !t.done).length + " to do"
                                    TasksSection { width: parent.width }
                                }
                            }
                            SectionStack {
                                id: stack
                                width: parent.width
                                names: root.leftNames
                                order: root.leftOrder
                                hidden: Battery.available ? [] : ["battery"]
                                comps: ({ clipboard: cClipboard, shots: cShots, notifrules: cRules, battery: cBattery, tasks: cTasks })
                                onMoved: list => Config.options.bars.sidebars.leftOrder = list
                            }
                        }

                        // ---- Right: sections
                        RightSections {
                            id: rightSections
                            visible: win.onRight
                            width: parent.width
                            query: win.query
                        }
                    }
                }

                // A slim scrollbar
                Rectangle {
                    visible: flick.contentHeight > flick.height + 2
                    x: parent.width - 8; width: 3; radius: 1.5
                    y: flick.y + (flick.height - height) * (flick.contentY / Math.max(1, flick.contentHeight - flick.height))
                    height: Math.max(24, flick.height * flick.height / flick.contentHeight)
                    color: BarStyle.border
                }

                // Any press inside pins a peeked panel. It refuses the press, so the control under it still gets it.
                MouseArea {
                    anchors { left: parent.left; right: parent.right; top: head.bottom; bottom: parent.bottom }
                    z: 100
                    onPressed: mouse => { if (!BarState.pinned) BarState.pinned = true; mouse.accepted = false }
                }
                }
            }
        }
    }
}
