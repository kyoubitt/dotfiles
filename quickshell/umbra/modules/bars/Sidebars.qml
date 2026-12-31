pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs
import qs.services
import qs.modules.common
import "ilya" as Ilya

// Two slide-in panels. Left: switches, volume and brightness, the computer, wallpapers, the latest screenshots, tasks. What the bar has a panel for
// (clock, song, battery, clipboard, messages) is not repeated. Right: pinned desktop widgets, timer, calculator,
// converter and notes; tabs of their own for the desktop widgets and the translator.
// Each is as tall as what is in it and sits in the middle of its edge.
// Open from the bar buttons or with `ipc call sidebars toggle left|right`: that pins the panel
// (click outside or Escape closes it). Resting the pointer on a screen edge only peeks: no click
// catcher, the panel leaves with the pointer, and touching anything inside pins it.
Scope {
    id: root

    readonly property var options: Config.options?.bars?.sidebars ?? ({})
    // The movable sections under the fixed part of the quick panel, in the saved order.
    readonly property var leftNames: ["phone", "apps", "sound", "computer", "walls", "shots", "tasks"]
    readonly property bool phoneOn: Config.options?.bars?.extras?.phone?.on ?? false
    readonly property var leftOrder: {
        const saved = Config.options?.bars?.sidebars?.leftOrder ?? []
        return saved.filter(n => root.leftNames.includes(n)).concat(root.leftNames.filter(n => !saved.includes(n)))
    }

    // Everything tucks away when the overview opens or the screen locks.
    readonly property bool overview: NiriService.inOverview
    readonly property bool locked: GlobalStates.screenLocked
    onOverviewChanged: if (overview) BarState.closeAll()
    onLockedChanged: if (locked) BarState.closeAll()

    IpcHandler {
        target: "sidebars"
        function toggle(side: string): void { BarState.toggleSidebar(side === "right" ? "right" : "left") }
        function close(): void { BarState.closeAll() }
        function widgets(): void { GlobalStates.settingsOpen = false; BarState.editWidget("") }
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
            readonly property bool onRight: displaySide === "right"
            // How far the panel has grown out of its screen edge (iNiR's morph): 0 = a thin band on the edge, 1 = open.
            property real progress: 0
            onOnChanged: { progress = on ? 1 : 0; if (!on) { tab = "main" } }
            Behavior on progress { NumberAnimation { id: slide; duration: win.on ? BarStyle.motionNormal : BarStyle.motionFast; easing.type: win.on ? Easing.OutExpo : Easing.InCubic } }
            Binding { target: BarState; property: "panelEnter"; value: win.progress }
            onWantedChanged: {
                if (wanted === "") { on = false; swapTimer.stop(); return }
                if (displaySide === "" || displaySide === wanted) { displaySide = wanted; on = true; askFor(); return }
                on = false
                swapTimer.restart()
            }
            function askFor(): void { if (BarState.askTab !== "") { if (displaySide === "right") tab = BarState.askTab; BarState.askTab = "" } }
            Timer {
                id: swapTimer
                interval: 60
                onTriggered: { win.swapping = true; win.displaySide = win.wanted; settle.start() }
            }
            Timer { id: settle; interval: 30; onTriggered: { win.swapping = false; win.on = win.wanted !== ""; win.askFor() } }

            screen: modelData
            visible: !NiriService.inOverview && (wanted !== "" || on || win.progress > 0.001)
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            anchors { left: true; right: true; top: true; bottom: true }
            WlrLayershell.namespace: "quickshell:umbra-sidebar"
            WlrLayershell.layer: WlrLayer.Overlay
            // Pinned panels take the keyboard so Escape works at once; a peek never steals it.
            WlrLayershell.keyboardFocus: win.wanted === "" ? WlrKeyboardFocus.None : ((BarState.pinned || win.tab !== "main") ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.OnDemand)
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

            SoftWallpaper { id: paper; screen: Qt.size(win.width, win.height); on: BarStyle.blur }
            GlassSheet { id: glass; wall: paper; visible: panel.visible; edge: win.onRight ? "right" : "left"; x: panel.x; y: panel.y; width: panel.width; height: panel.height }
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
                // In the middle of its edge. While the pointer is on it, a section that opens or closes leaves the top where it
                // is (only moving up when there is no room left below), so the header under the pointer stays there.
                readonly property real first: BarStyle.barHeight + 2 * BarStyle.flare + 4
                readonly property real last: win.height - BarStyle.flare - 6
                readonly property real room: last - first
                readonly property real goal: Math.round(Math.min(room, wants))
                readonly property real middle: Math.round(Math.max(first, Math.min(last - goal, (win.height - goal) / 2)))
                readonly property bool still: win.on && p > 0.9 && (panelHover.hovered || holdHover.hovered)
                property real top0: middle
                function place(): void { top0 = still ? Math.max(first, Math.min(top0, last - goal)) : middle }
                onGoalChanged: place()
                onMiddleChanged: place()
                onStillChanged: if (!still) later.restart(); else later.stop()
                Timer { id: later; interval: 350; onTriggered: panel.place() }
                y: top0
                Behavior on y { enabled: win.on && panel.p > 0.9; NumberAnimation { duration: BarStyle.motionNormal; easing.type: Easing.OutCubic } }
                readonly property real wants: win.tab !== "main" ? room : flick.y + column.implicitHeight + 20
                height: goal
                Behavior on height { enabled: win.on && panel.p > 0.9; NumberAnimation { duration: BarStyle.motionNormal; easing.type: Easing.OutCubic } }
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
                // Something being dragged does not hover, so a panel it opened waits for it; dropped here it becomes a shortcut.
                DropArea { id: panelDrop; width: panel.width; height: panel.height; enabled: !win.onRight; onEntered: d => d.accepted = d.hasUrls; onDropped: d => Shortcuts.take(d) }
                Timer { interval: BarState.byDrag ? 2500 : 280; running: win.on && !BarState.pinned && !panelHover.hovered && !holdHover.hovered && !panelDrop.containsDrag; onTriggered: BarState.closeAll() }

                // The content keeps its full size and is uncovered as the body grows, fading in from a third of the way.
                Item {
                    id: inner
                    width: panel.fullWidth
                    height: parent.height
                    x: win.onRight ? panel.width - panel.fullWidth : 0
                    opacity: Math.max(0, Math.min(1, (panel.p - 0.3) / 0.7))
                    scale: 0.97 + 0.03 * panel.p
                    transformOrigin: win.onRight ? Item.Right : Item.Left

                PanelHeader {
                    id: head
                    visible: !win.onRight
                    x: 20; y: 14; width: parent.width - 40
                    avatar: true
                    title: Config.options?.account?.name || SystemInfo.displayName
                    PanelButton { tone: "plain"; radius: 19; size: 38; iconSize: 20; icon: "settings"; tip: "Settings"; onTapped: { BarState.closeAll(); GlobalStates.settingsOpen = true } }
                    PanelButton { tone: "plain"; radius: 19; size: 38; iconSize: 20; icon: "lock"; tip: "Lock"; onTapped: { BarState.closeAll(); Quickshell.execDetached(["qs", "ipc", "--pid", String(Quickshell.processId), "call", "lockScreen", "lock"]) } }
                    PanelButton { tone: "plain"; radius: 19; size: 38; iconSize: 20; icon: "power_settings_new"; tip: "Power"; onTapped: { BarState.closeAll(); GlobalStates.sessionOpen = true } }
                }
                Segments {
                    id: tabs
                    visible: win.onRight
                    x: 20; y: 18; width: parent.width - 40
                    items: [{ v: "main", t: "Tools" }, { v: "widgets", t: "Widgets" }, { v: "translate", t: "Translate" }]
                    value: win.tab; onPicked: v => win.tab = v
                }

                Translator {
                    visible: win.tab === "translate"
                    anchors.fill: parent
                    anchors.margins: 20
                    anchors.topMargin: 70
                    anchors.bottomMargin: 16
                }

                Loader {
                    active: win.onRight && win.tab === "widgets" && panel.p > 0
                    visible: active
                    anchors { fill: parent; margins: 20; topMargin: 74; bottomMargin: 16 }
                    sourceComponent: Component { WidgetsTab { screenRef: win.screen; onDone: BarState.closeAll() } }
                }

                Flickable {
                    id: flick
                    visible: win.tab === "main"
                    anchors.fill: parent
                    anchors.margins: 20
                    anchors.topMargin: win.onRight ? 70 : 76
                    anchors.bottomMargin: 10
                    contentHeight: column.implicitHeight + 6
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    flickableDirection: Flickable.VerticalFlick
                    onContentYChanged: if (moving) BarState.scrolledAt = Date.now()

                    Column {
                        id: column
                        width: parent.width
                        spacing: 12

                        // ---- Left: quick panel
                        Column {
                            visible: !win.onRight
                            width: parent.width
                            spacing: 14
                            QuickToggles { width: parent.width }
                            QuickSliders { width: parent.width; screen: win.screen }
                            Component {
                                id: cShots
                                AccordionSection {
                                    width: stack.width
                                    name: "shots"; icon: "screenshot_region"; title: "Screenshots and videos"
                                    empty: shotsBody.files.length === 0
                                    summary: empty ? "Nothing yet" : "The latest " + shotsBody.files.length
                                    ScreenshotsSection { id: shotsBody; width: parent.width }
                                }
                            }
                            Component {
                                id: cTasks
                                AccordionSection {
                                    width: stack.width
                                    name: "tasks"; icon: "checklist"; title: "Tasks"
                                    readonly property int todo: Todo.list.filter(t => !t.done).length
                                    summary: todo === 0 ? "Nothing to do" : todo + " to do"
                                    TasksSection { width: parent.width }
                                }
                            }
                            Component {
                                id: cApps
                                AccordionSection {
                                    width: stack.width
                                    name: "apps"; icon: "apps"; title: "Apps and folders"
                                    summary: Shortcuts.list.length === 0 ? "Drop something here" : Shortcuts.list.slice(0, 4).map(k => Shortcuts.name(k)).join(", ")
                                    ShortcutsGrid { width: parent.width }
                                }
                            }
                            Component {
                                id: cSound
                                AccordionSection {
                                    width: stack.width
                                    name: "sound"; icon: "graphic_eq"; title: "Sound per app"
                                    readonly property var playing: Ilya.Audio.apps.map(n => Ilya.Audio.getNodeAppName(n))
                                    summary: playing.length === 0 ? "Nothing is playing" : [...new Set(playing)].join(", ")
                                    Column {
                                        width: parent.width; spacing: 14
                                        BarText { visible: Ilya.Audio.apps.length === 0; text: "Nothing is playing"; color: BarStyle.subtext }
                                        SoundApps { visible: Ilya.Audio.apps.length > 0 }
                                        SoundOutputs {}
                                    }
                                }
                            }
                            Component {
                                id: cComputer
                                AccordionSection {
                                    width: stack.width
                                    name: "computer"; icon: "monitoring"; title: "Computer"
                                    summary: "Processor, memory, heat, disk"
                                    ComputerSection { width: parent.width; watching: win.on && !win.onRight && parent.parent.expanded }
                                }
                            }
                            Component {
                                id: cWalls
                                AccordionSection {
                                    width: stack.width
                                    name: "walls"; icon: "wallpaper"; title: "Wallpapers"
                                    summary: "The colours follow"
                                    WallpaperSection { width: parent.width; watching: win.on && !win.onRight && parent.parent.expanded }
                                }
                            }
                            Component {
                                id: cPhone
                                AccordionSection {
                                    width: stack.width
                                    name: "phone"; icon: "smartphone"; title: "Phone"
                                    summary: Phone.summary
                                    PhoneSection { width: parent.width; watching: win.on && !win.onRight && parent.parent.expanded }
                                }
                            }
                            SectionStack {
                                id: stack
                                width: parent.width
                                names: root.leftNames
                                order: root.leftOrder
                                hidden: [...(Config.options?.bars?.sidebars?.leftHidden ?? [])].concat(root.phoneOn ? [] : ["phone"])
                                comps: ({ phone: root.phoneOn ? cPhone : null, apps: cApps, sound: cSound, computer: cComputer, walls: cWalls, shots: cShots, tasks: cTasks })
                                onMoved: list => Config.options.bars.sidebars.leftOrder = list
                            }
                        }

                        // ---- Right: sections
                        RightSections {
                            id: rightSections
                            visible: win.onRight
                            watching: win.on && win.onRight && win.tab === "main"
                            screenRef: win.screen
                            width: parent.width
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
                    anchors.fill: parent
                    z: 100
                    onPressed: mouse => { if (!BarState.pinned) BarState.pinned = true; mouse.accepted = false }
                }
                }
            }
        }
    }
}
