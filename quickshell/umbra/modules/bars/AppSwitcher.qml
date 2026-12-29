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

// The window switcher, most recently used first: the windows stand behind each other like cards in a box, the chosen one
// in front; moving along flips it away and brings the next one forward.
//  - Alt+Tab (niri bind -> `ipc call switcher next`): each press moves along, releasing Alt switches.
//  - `ipc call switcher toggle` (the "Windows" buttons): stays open for the mouse. Click
//    switches, wheel moves, middle click closes a window, click outside leaves.
// Thumbnails are taken when the switcher opens (windows with a stale one only); until one arrives
// there is the app icon.
Scope {
    id: root

    property bool open: false
    property bool sticky: false
    property int index: 0
    property var entries: []
    property int turn: 0                    // like index, but it counts on past the ends, so the stack turns the way it was asked to

    // Settings > Extras: "flip" and "slices" show pictures, "list" only names, "none" nothing at all, it just switches
    readonly property string look: Config.options?.bars?.extras?.tabs?.look ?? "flip"
    readonly property bool previews: look === "slices" || look === "flip"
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
        root.entries = next
        root.index = Math.min(root.index, next.length - 1)
        root.turn = root.index
    }

    // If the release of Alt is never seen (a very quick tap), an untouched list still lands somewhere.
    Timer { id: idle; interval: 1800; onTriggered: root.commit() }

    // The Alt+Tab keys arrive through a FIFO (scripts/switcher-key.sh): a few milliseconds, where a
    // `qs ipc` call takes close to a tenth of a second. `cat` ends when a writer closes, then listens again; it goes when the shell goes.
    Process {
        id: keyPipe
        running: true
        command: ["sh", "-c", "f=\"$XDG_RUNTIME_DIR/umbra-switcher\"; pkill -f \"^cat $f\\$\" 2>/dev/null; [ -p \"$f\" ] || { rm -f \"$f\"; mkfifo -m 600 \"$f\"; }; exec setpriv --pdeathsig TERM cat \"$f\""]
        stdout: SplitParser {
            onRead: line => {
                const c = line.trim()
                if (c === "next") root.show(1)
                else if (c === "prev") root.show(-1)
                else if (c === "overview") BarState.overview()
                else if (c === "toggle") { if (root.open) root.cancel(); else root.begin(true, 1) }
            }
        }
        onExited: reopen.start()
    }
    Timer { id: reopen; interval: 2; onTriggered: keyPipe.running = true }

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
                anchors.fill: parent
                color: "black"
                opacity: root.revealed ? ({ list: 0.22, none: 0, flip: 0.7 })[root.look] ?? 0.58 : 0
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

            Loader { anchors.fill: parent; active: root.open && win.mine && root.look !== "none"; sourceComponent: root.look === "list" ? listLook : root.look === "slices" ? sliceLook : flipLook }

            // ---- Flip: turned cards one behind the other, the chosen one in front
            Component {
                id: flipLook
                Item {
                    id: box
                    readonly property int n: root.entries.length
                    readonly property real k: Math.min(1, win.width / 1920, win.height / 1080)
                    readonly property real tall: Math.round(590 * k)
                    // where the front is; every card is so many steps behind it
                    property real at: root.turn
                    Behavior on at { enabled: root.revealed; NumberAnimation { duration: BarStyle.ms(260); easing.type: Easing.OutCubic } }
                    property real rise: root.revealed ? 1 : 0
                    Behavior on rise { NumberAnimation { duration: BarStyle.ms(240); easing.type: Easing.OutCubic } }

                    Repeater {
                        model: ScriptModel { values: root.entries; objectProp: "id" }
                        delegate: Item {
                            id: leaf
                            required property var modelData
                            required property int index
                            // -1 to 0: flipping away past the viewer. 0: in front. 1, 2, ...: behind it
                            readonly property real d: { const m = ((index - box.at) % box.n + box.n) % box.n; return m > box.n - 1 + 0.001 ? m - box.n : m }
                            readonly property bool leaving: d < -0.001
                            readonly property real deep: Math.max(0, d) * box.rise
                            readonly property bool picked: root.index === index
                            readonly property real aspect: { const s = modelData.layout?.window_size ?? [16, 9]; return Math.max(0.62, Math.min(1.72, s[0] / Math.max(1, s[1]))) }
                            readonly property real size: leaving ? 1 - d * 0.5 : Math.pow(0.86, deep)
                            property real back: 1                         // one that comes round to the end fades in there
                            NumberAnimation { id: arrive; target: leaf; property: "back"; from: 0; to: 1; duration: BarStyle.ms(160) }
                            onLeavingChanged: if (!leaving && d > 0.5) arrive.restart()

                            height: box.tall; width: Math.round(height * aspect)
                            x: Math.round(box.width * 0.5 - width / 2 - Math.min(3, box.n - 1) * 62 * box.k * box.rise)
                            y: Math.round(box.height * 0.5 - height / 2 + 6 * box.k)
                            z: leaving ? 100 : 50 - d
                            visible: opacity > 0.01
                            opacity: leaving ? Math.max(0, 1 + d * 1.5) : back * Math.max(0, Math.min(1, 6.5 - d)) * (picked ? 1 : box.rise)
                            transform: [
                                Rotation { origin.x: leaf.width * 0.5; origin.y: leaf.height / 2; axis { x: 0; y: 1; z: 0 } angle: leaf.leaving ? leaf.d * 70 : -34 * Math.min(1, leaf.deep) },
                                Scale { origin.x: leaf.width / 2; origin.y: leaf.height / 2; xScale: leaf.size; yScale: leaf.size },
                                Translate {
                                    x: box.k * (leaf.leaving ? leaf.d * 620 : 470 * (1 - Math.pow(0.7, leaf.deep)) / 0.7 + 60 * Math.min(1, leaf.deep))
                                    y: box.k * (leaf.leaving ? -leaf.d * 40 : -62 * (1 - Math.pow(0.8, leaf.deep)) / 0.8)
                                }
                            ]
                            // drawn flat first, with a clear edge around it: a turned card keeps smooth sides
                            layer.enabled: deep > 0.001 || leaving
                            layer.smooth: true
                            layer.sourceRect: Qt.rect(-3, -3, width + 6, height + 6)

                            ClippingRectangle {
                                anchors.fill: parent
                                radius: BarStyle.radiusPane; color: BarStyle.surface
                                SmartAppIcon { anchors.centerIn: parent; visible: shot.status !== Image.Ready; icon: root.iconFor(leaf.modelData); iconSize: 128 }
                                Image {
                                    id: shot
                                    anchors.fill: parent
                                    source: leaf.d < 7 ? (WindowPreviewService.getPreviewUrl(leaf.modelData.id) ?? "") : ""; sourceSize.width: 960
                                    fillMode: Image.PreserveAspectCrop; verticalAlignment: Image.AlignTop; asynchronous: true; cache: false; retainWhileLoading: true
                                }
                                // further back is darker, and light falls on the near side of a turned card
                                Rectangle { anchors.fill: parent; color: "black"; opacity: Math.min(0.55, 0.12 * leaf.deep) - (hover.hovered && !leaf.picked ? 0.1 : 0) }
                                Rectangle {
                                    anchors.fill: parent; opacity: Math.min(1, leaf.deep) + (leaf.leaving ? -leaf.d : 0)
                                    gradient: Gradient { orientation: Gradient.Horizontal; GradientStop { position: 0; color: Qt.rgba(1, 1, 1, 0.1) } GradientStop { position: 0.35; color: "transparent" } GradientStop { position: 1; color: Qt.rgba(0, 0, 0, 0.35) } }
                                }
                                SmartAppIcon { visible: opacity > 0; opacity: Math.min(1, leaf.deep); anchors { right: parent.right; bottom: parent.bottom; margins: 22 } icon: root.iconFor(leaf.modelData); iconSize: 56 }
                            }
                            Rectangle { anchors.fill: parent; radius: BarStyle.radiusPane; color: "transparent"; border.width: leaf.picked ? 2 : 1; border.color: leaf.picked ? BarStyle.accent : Qt.rgba(1, 1, 1, 0.16) }
                            HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
                            TapHandler { onTapped: { root.index = leaf.index; root.commit() } }
                            TapHandler { acceptedButtons: Qt.MiddleButton; onTapped: root.closeWindow(leaf.index) }
                        }
                    }
                    // what it is
                    Row {
                        id: what
                        readonly property var w: root.entries[root.index] ?? null
                        x: Math.round((box.width - width) / 2 - Math.min(3, box.n - 1) * 62 * box.k)      // under the front one
                        y: Math.round(box.height / 2 + box.tall / 2 + 36 * box.k); spacing: 14; opacity: box.rise
                        SmartAppIcon { anchors.verticalCenter: parent.verticalCenter; icon: root.iconFor(what.w); iconSize: 38 }
                        BarText {
                            anchors.verticalCenter: parent.verticalCenter; width: Math.min(implicitWidth, 760 * box.k); elide: Text.ElideRight; textFormat: Text.PlainText
                            text: root.nameOf(what.w); font.pixelSize: BarStyle.px(23); font.weight: Font.Bold; color: "#ffffff"
                        }
                    }
                }
            }

            // ---- Slices: the chosen window large in the middle, the others lean away beside it as slim slices
            Component {
                id: sliceLook
                Item {
                    id: stage
                    readonly property int n: root.entries.length
                    readonly property real k: Math.min(1, win.width / 1920, win.height / 1000)
                    readonly property real big: Math.round(540 * k)
                    readonly property real slim: Math.round(112 * k)
                    function wide(w: var): real { const s = w?.layout?.window_size ?? [16, 9]; return Math.round(Math.max(big * 0.72, Math.min(big * 1.72, big * s[0] / Math.max(1, s[1])))) }
                    readonly property real mid: wide(root.entries[root.index])
                    opacity: root.revealed ? 1 : 0
                    scale: root.revealed ? 1 : 0.95
                    Behavior on opacity { NumberAnimation { duration: BarStyle.ms(130) } }
                    Behavior on scale { NumberAnimation { duration: BarStyle.ms(220); easing.type: Easing.OutCubic } }

                    Repeater {
                        model: ScriptModel { values: root.entries; objectProp: "id" }
                        delegate: Item {
                            id: card
                            required property var modelData
                            required property int index
                            // how far from the middle, the short way round
                            readonly property int off: { const h = Math.floor(stage.n / 2); return ((index - root.index + stage.n + h) % stage.n) - h }
                            readonly property int far: Math.abs(off)
                            readonly property bool picked: off === 0
                            readonly property string preview: root.previews && far < 6 ? (WindowPreviewService.getPreviewUrl(modelData.id) ?? "") : ""
                            readonly property bool moving: root.revealed     // the first picture is simply there
                            property real lean: picked ? 0 : off < 0 ? 0.13 : -0.13
                            z: 20 - far
                            width: picked ? stage.mid : stage.slim
                            height: picked ? stage.big : Math.round(stage.big * (0.86 - 0.05 * far))
                            x: Math.round(stage.width / 2 - width / 2 + (picked ? 0 : Math.sign(off) * (stage.mid / 2 + 40 * stage.k + stage.slim / 2 + (far - 1) * (stage.slim + 16 * stage.k))))
                            y: Math.round(stage.height / 2 - 30 * stage.k - height / 2)
                            opacity: far > 4 ? 0 : 1
                            visible: opacity > 0
                            transform: Matrix4x4 { matrix: Qt.matrix4x4(1, card.lean, 0, -card.lean * card.height / 2, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1) }
                            component Glide: NumberAnimation { duration: BarStyle.ms(230); easing.type: Easing.OutCubic }
                            Behavior on x { enabled: card.moving; Glide {} }
                            Behavior on y { enabled: card.moving; Glide {} }
                            Behavior on width { enabled: card.moving; Glide {} }
                            Behavior on height { enabled: card.moving; Glide {} }
                            Behavior on lean { enabled: card.moving; Glide {} }
                            Behavior on opacity { enabled: card.moving; Glide {} }

                            ClippingRectangle {
                                anchors.fill: parent
                                radius: card.picked ? BarStyle.radiusPane : BarStyle.radiusMedium
                                color: BarStyle.surface
                                SmartAppIcon {
                                    anchors.centerIn: parent
                                    visible: shot.status !== Image.Ready
                                    icon: root.iconFor(card.modelData); iconSize: card.picked ? 112 : 48
                                }
                                Image {
                                    id: shot
                                    // as large as in the middle all the time, so a slice is a cut through the window and not a small copy
                                    anchors.centerIn: parent
                                    width: Math.max(parent.width, Math.round(parent.height * (stage.wide(card.modelData) / stage.big))); height: parent.height
                                    source: card.preview; sourceSize.width: 900
                                    fillMode: Image.PreserveAspectCrop; verticalAlignment: Image.AlignTop
                                    asynchronous: true; cache: false
                                    opacity: status === Image.Ready ? 1 : 0
                                    Behavior on opacity { NumberAnimation { duration: BarStyle.ms(150) } }
                                }
                                Rectangle { anchors.fill: parent; color: "black"; opacity: card.picked ? 0 : hover.hovered ? 0.05 : 0.12 + 0.1 * card.far; Behavior on opacity { NumberAnimation { duration: BarStyle.ms(160) } } }
                                SmartAppIcon {
                                    visible: !card.picked && shot.status === Image.Ready
                                    anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 18 }
                                    icon: root.iconFor(card.modelData); iconSize: Math.round(40 * stage.k)
                                }
                            }
                            Rectangle { anchors.fill: parent; radius: card.picked ? BarStyle.radiusPane : BarStyle.radiusMedium; color: "transparent"; border.width: card.picked ? 2 : 1; border.color: card.picked ? BarStyle.accent : Qt.rgba(1, 1, 1, 0.12) }
                            HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
                            TapHandler { onTapped: { root.index = card.index; root.commit() } }
                            TapHandler { acceptedButtons: Qt.MiddleButton; onTapped: root.closeWindow(card.index) }
                        }
                    }
                    // what it is, under the middle one
                    Row {
                        readonly property var w: root.entries[root.index] ?? null
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: Math.round(stage.height / 2 + stage.big / 2 + 2); spacing: 12
                        SmartAppIcon { anchors.verticalCenter: parent.verticalCenter; icon: root.iconFor(parent.w); iconSize: 30 }
                        BarText {
                            anchors.verticalCenter: parent.verticalCenter; width: Math.min(implicitWidth, 640 * stage.k); elide: Text.ElideRight; textFormat: Text.PlainText
                            text: root.nameOf(parent.w); font.pixelSize: BarStyle.px(18); font.weight: Font.DemiBold; color: "#ffffff"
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
                        GlassPane { anchors.fill: parent }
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
