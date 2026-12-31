pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs
import qs.modules.common
import qs.services

// Small shared state for the bar modules. A side panel and a bar popup are never open together.
Singleton {
    // "", "left" or "right": which side panel is open.
    property string sidebar: ""
    // the capture panel (Alt+Z), on the left like the quick panel; never open together with the others
    property bool capture: false
    onCaptureChanged: { tipOwner = ""; if (capture) { sidebar = ""; GlobalStates.barPopup = null } }
    onCloseOverlays: capture = false
    // While a tab is open its glass is drawn by the popup's window, in one piece, and the bar's icons sit above it: two
    // blurred windows side by side show a line where they meet. `taken` is the window saying it is on screen.
    property bool popupTaken: false
    property bool islandTaken: false
    // a window as big as the screen covers the bar; popups then go over it
    readonly property bool covered: {
        const w = NiriService.activeWindow?.layout?.window_size, s = GlobalStates.focusedScreen ?? Quickshell.screens[0]
        return !!w && !!s && w[0] >= s.width - 2 && w[1] >= s.height - 2
    }
    // Whether the top bar is on screen right now, so banners sit under it or up at the edge.
    property bool barShown: true
    // The last thing used here was a finger; and whether this computer has a touchscreen at all (a direct input device).
    property bool deskTyping: false      // the pointer is on a desktop card you can type in
    property bool touch: false
    property bool capsOn: false          // Caps Lock, as its light says (Osd looks)
    // the volume pill and the dock share the bottom edge: the dock makes room, unless it is in use
    property bool pillLow: false
    property bool pillRaised: false     // the pill stands on the dock, where the names of the apps would be
    property real dockHeld: 0           // how high the dock stands while the pointer is on it
    property double touchedAt: 0
    function touched(): void { touch = true; touchedAt = Date.now() }
    property bool hasTouch: false
    property Process touchLook: Process { running: true; command: ["grep", "-qx", "B: PROP=2", "/proc/bus/input/devices"]; onExited: code => hasTouch = code === 0 }
    // When a panel last scrolled (Roll waits for that), and whether the touchpad scrolls the natural way round.
    property double scrolledAt: 0
    property bool naturalScroll: false
    property FileView niriConf: FileView {
        path: Quickshell.env("HOME") + "/.config/niri/config.kdl"; watchChanges: true; printErrors: false
        onFileChanged: reload()
        onLoaded: naturalScroll = /touchpad\s*\{[^}]*^\s*natural-scroll\s*(true)?\s*$/m.test(text().replace(/\/\/.*$/gm, ""))
    }
    // The one hover label allowed on screen (see BarTip).
    property string tipOwner: ""
    // A click that opens a panel or popup takes the pointer away from the bar without a "leave",
    // so a label can stay claimed by the last item clicked. Any such change drops the label.
    onSidebarChanged: { tipOwner = ""; if (sidebar !== "") capture = false }
    readonly property var openPopup: GlobalStates.barPopup
    onOpenPopupChanged: { tipOwner = ""; if (openPopup) { sidebar = ""; capture = false } }
    // Opened by a click or a command: stays until dismissed. Opened by the screen edge: leaves with the pointer.
    property bool pinned: true
    // How far the open side panel has grown (0 to 1); sections arrive in turn as it passes their share.
    property real panelEnter: 1
    // The three bar tabs. A popup is its tab grown down: `w` and `h` are the size it grows to, `p` how far it has.
    component Sheet: QtObject {
        id: sh
        property bool open: false
        property bool hurry: false      // messages: readable first, pretty second
        property real w: 0
        property real h: 0
        property real rest: 0            // the closed tab's own width
        property color light: "transparent"     // on the tab, carried on by the popup's glass
        // width runs a little ahead of the drop, like something poured: both pass the mark slightly and settle
        property real p: open ? 1 : 0
        property real q: open ? 1 : 0
        Behavior on p { NumberAnimation { duration: sh.open ? BarStyle.ms(sh.hurry ? 150 : BarStyle.liquid ? 210 : 170) : BarStyle.ms(120); easing.type: sh.open ? (BarStyle.liquid ? Easing.OutBack : Easing.OutQuint) : Easing.InOutCubic; easing.overshoot: 0.7 } }
        Behavior on q { NumberAnimation { duration: sh.open ? BarStyle.ms(sh.hurry ? 130 : BarStyle.liquid ? 180 : 170) : BarStyle.ms(130); easing.type: sh.open ? (BarStyle.liquid ? Easing.OutBack : Easing.OutQuint) : Easing.InOutCubic; easing.overshoot: 0.5 } }
        Behavior on w { enabled: sh.p > 0.5; NumberAnimation { duration: BarStyle.ms(180); easing.type: BarStyle.settle; easing.overshoot: 0.6 } }
        Behavior on h { enabled: sh.p > 0.5; NumberAnimation { duration: BarStyle.ms(180); easing.type: BarStyle.settle; easing.overshoot: 0.6 } }
        readonly property real width: rest + Math.max(0, w - rest) * Math.max(0, q)
        readonly property real drop: h * Math.max(0, p)
    }
    readonly property Sheet left: Sheet {}
    readonly property Sheet middle: Sheet {}
    readonly property Sheet right: Sheet {}
    // a message opening the middle tab (NotificationIsland)
    readonly property Sheet island: Sheet { hurry: true }
    function sheet(side: string): Sheet { return side === "left" ? left : side === "right" ? right : middle }
    // which bar item the open popup belongs to
    readonly property string litItem: {
        const k = openPopup?.kind ?? ""
        return ({ wifi: "wifi", bt: "bt", today: "timedate", media: "media", volume: "vol", battery: "bat", notifications: "dnd", clipboard: "clip" })[k] ?? ""
    }
    // The widget board (arrange desktop cards) is open.
    property bool board: false
    // The bar editor shows its own live copy of the bar, so the real one steps out of sight meanwhile.
    property bool editingBar: false
    // The Widgets tab of the right panel: which widget it is about, and the tab the panel should open with.
    property string widget: ""
    property string askTab: ""
    function editWidget(name: string): void { closeAll(); widget = name; askTab = "widgets"; pinned = true; sidebar = "right" }
    property bool byDrag: false          // the panel was opened by something dragged to the edge
    function openBoard(): void { closeAll(); GlobalStates.settingsOpen = false; board = true }
    function toggleBoard(): void { if (board) board = false; else openBoard() }
    function toggleSidebar(side: string): void {
        GlobalStates.barPopup = null
        pinned = true
        sidebar = sidebar === side ? "" : side
    }
    function peek(side: string): void {
        GlobalStates.barPopup = null
        if (sidebar === "") { pinned = false; byDrag = false; sidebar = side }
    }
    // Asked of every full-screen overlay (wallpaper picker, switcher, ...) that holds the keyboard, by whatever
    // is about to take the screen over (the screenshot tool).
    signal closeOverlays()
    signal settingsPage(name: string)
    signal settingsRow(id: string)          // "p1g0r2": a row of Settings, as the search names it
    function closeAll(): void {
        sidebar = ""
        capture = false
        GlobalStates.barPopup = null
    }
}
