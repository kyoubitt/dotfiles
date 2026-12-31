import QtQuick
import Quickshell
import Quickshell.Wayland
import qs
import qs.services

// A message opens the bar's middle tab: the tab widens, the message hangs below it, and it draws back when its time is up.
// The newest shows first and the others wait behind it: scroll to look through them. Resting the pointer on it stops the
// clock. Click opens the app, a middle click or a swipe throws it away. It never takes the keyboard.
Scope {
    id: root

    readonly property var queue: Notifications.popupList
    property var current: null            // stays while the sheet closes over it
    readonly property bool calm: !GlobalStates.screenLocked
    // today opens from the same tab: a message then floats just under it
    readonly property bool under: BarState.middle.open || BarState.middle.p > 0.01
    readonly property bool open: queue.length > 0 && calm
    readonly property int at: queue.indexOf(current)
    property bool held: false

    Component.onCompleted: Notifications.ensureInitialized()
    Component.onDestruction: BarState.island.open = false
    Binding { target: BarState.island; property: "open"; value: root.open }

    onQueueChanged: {
        if (queue.length === 0) { left.stop(); return }
        const newest = queue[queue.length - 1]
        // a new one comes to the front, unless you are reading
        if (at < 0 || (!held && newest !== lastNewest)) show(newest)
        if (held && newest !== lastNewest) newest.timer?.stop()
        lastNewest = newest
    }
    property var lastNewest: null
    function show(n: var): void { if (n === root.current) return; root.current = n; if (win.sheet.p > 0.5) arrive.restart(); else { arrive.stop(); enter = 1 } arm() }
    function flip(by: int): void { if (queue.length > 1) show(queue[(Math.max(0, at) + by + queue.length) % queue.length]) }
    function throwAway(): void { if (at >= 0) Notifications.discardNotification(current.notificationId) }

    // ---- time left
    property real share: 0
    NumberAnimation { id: left; target: root; property: "share"; to: 0 }
    function arm(): void {
        left.stop()
        const t = current?.timer
        if (!t) { share = 0; return }
        const rest = Math.max(0, t.interval - (Date.now() - current.time))
        share = held ? 1 : Math.min(1, rest / t.interval)
        if (!held) { left.duration = rest; left.start() }
    }
    onHeldChanged: {
        if (held) { left.stop(); for (const n of queue) n.timer?.stop() }
        else {
            for (const n of queue) if (n.timer) { n.timer.interval = 3000; n.timer.restart() }
            if (current?.timer) { left.stop(); left.duration = 3000; left.start() }
        }
    }

    property real enter: 1
    NumberAnimation { id: arrive; target: root; property: "enter"; from: 0; to: 1; duration: BarStyle.ms(120); easing.type: Easing.OutCubic }

    PanelWindow {
        id: win
        readonly property var sheet: BarState.island
        readonly property real pad: 18
        readonly property SoftWallpaper paper: wall
        visible: root.calm && (root.open || sheet.p > 0.001)
        screen: Quickshell.screens.find(s => s.name === GlobalStates.focusedScreen?.name) ?? Quickshell.screens[0]
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        anchors { top: true }
        implicitWidth: sheet.w + 120; implicitHeight: root.under ? 1000 : 420
        WlrLayershell.namespace: "quickshell:umbra-notification"
        WlrLayershell.layer: BarState.covered ? WlrLayer.Overlay : WlrLayer.Top
        onVisibleChanged: if (!visible) { BarState.islandTaken = false; handover.seen = 0 }
            // two drawn frames, then the bar hands its glass over
        FrameAnimation {
                id: handover
                property int seen: 0
                running: win.visible && seen < 3
                onTriggered: if (++seen > 2) BarState.islandTaken = !root.under
            }
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        mask: Region { item: message }

        BackgroundEffect.blurRegion: root.under ? null : hanging
        SheetBlur { id: hanging; sheet: body }
        SoftWallpaper { id: wall; screen: Qt.size(win.screen.width, win.screen.height); on: BarStyle.blur }
        GlassSheet {
            id: body
            // the bar's middle tab grown down, or out of the bare edge when the bar is away
            readonly property real head: !root.under && BarState.barShown && !BarState.covered ? BarStyle.barHeight : 0     // the tab's part
            y: root.under ? BarStyle.barHeight + BarState.middle.drop + BarStyle.gutter : BarStyle.strip ? head : 0
            bare: root.under
            wall: win.paper; offset: Qt.point((win.paper.width - win.width) / 2, 0)
            color: BarStyle.pouring(win.sheet.p)
            GlassPane { visible: root.under; anchors.fill: parent; radius: BarStyle.radiusSheet; backdrop: wall.ready ? wall : null; bend: 0; origin: Qt.point((wall.width - win.width) / 2 + body.x, body.y) }
            visible: win.sheet.p > 0.001
            width: root.under ? win.sheet.w : win.sheet.width; height: (BarStyle.strip ? 0 : head) + win.sheet.drop
            x: Math.round((win.width - width) / 2)

            HoverHandler { id: over; onHoveredChanged: root.held = hovered }
            WheelHandler {
                property real travelled: 0
                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                onWheel: e => { travelled += e.angleDelta.y; if (Math.abs(travelled) >= 120) { root.flip(travelled > 0 ? 1 : -1); travelled = 0 } }
            }
            DragHandler {
                id: drag
                target: null; yAxis.enabled: false
                onActiveChanged: if (!active) { if (Math.abs(card.pull) > 90) root.throwAway(); back.restart() } else back.stop()
                onActiveTranslationChanged: if (active) card.pull = activeTranslation.x
            }
            // under the card, so its buttons keep their clicks to themselves
            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                cursorShape: Qt.PointingHandCursor
                onClicked: mouse => {
                    if (root.at < 0) return
                    if (mouse.button === Qt.MiddleButton) { root.throwAway(); return }
                    const n = root.current
                    if (n.actions.some(a => a.identifier === "default")) Notifications.attemptInvokeAction(n.notificationId, "default", true)
                    else { if (n.notification) Notifications._focusOrLaunchFromNotifServerNotif(n.notification); Notifications.timeoutNotification(n.notificationId) }
                }
            }

            Item {
                id: message
                anchors { fill: parent; topMargin: BarStyle.strip ? 0 : body.head } clip: true
                opacity: Math.min(1, win.sheet.p * 6)
                NotificationCard {
                    id: card
                    property real pull: 0
                    NumberAnimation { id: back; target: card; property: "pull"; to: 0; duration: BarStyle.ms(200); easing.type: Easing.OutCubic }
                    width: win.sheet.w - 2 * win.pad; height: implicitHeight
                    x: Math.round((parent.width - width) / 2 + pull)
                    y: Math.round(win.pad - 4 + 10 * (1 - root.enter))
                    opacity: root.enter * (1 - Math.min(0.7, Math.abs(pull) / 260))
                    notif: root.current
                    more: Math.max(0, root.queue.length - 1)
                    onAct: id => Notifications.attemptInvokeAction(root.current.notificationId, id, true)
                }
                // the time it has left; none on a message that waits for you
                Rectangle {
                    anchors { bottom: parent.bottom; bottomMargin: 7; horizontalCenter: parent.horizontalCenter }
                    width: (win.sheet.w - 2 * win.pad) * root.share; height: 3; radius: 1.5
                    color: BarStyle.accent; opacity: root.held ? 0.35 : 0.9
                }
            }
        }
        Binding { target: win.sheet; property: "w"; value: 460 }
        Binding { target: win.sheet; property: "h"; value: card.implicitHeight + 2 * win.pad }
    }
}
