pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs
import qs.services
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import qs.modules.bars
import qs.modules.lockScreen

Scope {
    id: root

    // One round button of the bar. Hold it (mouse, finger or Enter): a ring closes around it, and when it is whole the action runs.
    // Letting go opens it again. The heavier the action, the longer the hold. Hold-to-confirm is ilyamiro's idea (serpantinum).
    component SessionButton: Item {
        id: sb
        required property string icon
        property color tone: BarStyle.accent
        property color ink: BarStyle.onAccent
        property bool danger: false
        property real weight: 1
        property bool selected: false
        readonly property bool lit: hold.resting || hold.holding
        readonly property alias hovered: hold.hovered
        readonly property alias face: disc
        signal activated()
        signal tapped()
        function press(): void { hold.keyDown() }
        function release(): void { hold.keyUp() }
        readonly property real fill: hold.fired ? 1 : Math.max(0, (hold.level - 0.5) * 2)
        width: 88; height: 88

        Rectangle {
            id: disc
            property real bob: 0
            anchors.centerIn: parent; width: 64; height: 64; radius: 32
            color: sb.lit ? sb.tone : "transparent"
            Behavior on color { ColorAnimation { duration: BarStyle.motionFast } }
            scale: (hold.holding ? 1.02 : sb.lit ? 1.16 : 1) + disc.bob
            Behavior on scale { NumberAnimation { duration: BarStyle.motionNormal; easing.type: Easing.OutBack; easing.overshoot: 1.4 } }
            BarIcon { anchors.centerIn: parent; name: sb.icon; size: 30; fill: 1; color: sb.lit ? sb.ink : sb.danger ? sb.tone : BarStyle.text; Behavior on color { ColorAnimation { duration: BarStyle.motionFast } } }
        }
        Shape {
            anchors.centerIn: parent; width: 84; height: 84; visible: sb.fill > 0.001; preferredRendererType: Shape.CurveRenderer
            ShapePath { strokeColor: Qt.alpha(sb.tone, 0.25); strokeWidth: 4; fillColor: "transparent"; PathAngleArc { centerX: 42; centerY: 42; radiusX: 40; radiusY: 40; startAngle: 0; sweepAngle: 360 } }
            ShapePath { strokeColor: sb.tone; strokeWidth: 4; fillColor: "transparent"; capStyle: ShapePath.RoundCap; PathAngleArc { centerX: 42; centerY: 42; radiusX: 40; radiusY: 40; startAngle: -90; sweepAngle: 360 * sb.fill } }
        }
        // a quick tap only nudges it: it does nothing until it is held
        SequentialAnimation {
            id: nudge
            NumberAnimation { target: disc; property: "bob"; to: -0.12; duration: 80; easing.type: Easing.OutQuad }
            NumberAnimation { target: disc; property: "bob"; to: 0; duration: 260; easing.type: Easing.OutBack }
        }
        HoldLogic {
            id: hold
            anchors.fill: parent
            weight: sb.weight
            base: Math.max(0.2, (Config.options?.bars?.power?.hold ?? 650) / 1000 - 0.1)
            selected: sb.selected
            onActivated: sb.activated()
            onTapped: { nudge.restart(); sb.tapped() }
        }
    }

    // updates being installed: pacman keeps this file while it works
    FileView { id: pacman; path: GlobalStates.sessionOpen ? "/var/lib/pacman/db.lck" : ""; printErrors: false; property bool busy: false; onLoaded: busy = true; onLoadFailed: e => busy = e === FileViewError.PermissionDenied }

    LazyLoader {
        active: GlobalStates.sessionOpen

        PanelWindow {
            id: panelWindow
            WlrLayershell.namespace: "quickshell:sessionScreen"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
            WlrLayershell.exclusionMode: ExclusionMode.Ignore
            exclusiveZone: 0
            color: "transparent"

            anchors { top: true; bottom: true; left: true; right: true }

            // The whole menu fades in on open. Once a capsule has fired, everything except Lock is flooded by its liquid
            // (ExitFx) and what is under the flood stops drawing; Lock keeps the blurred backdrop for the lock screen.
            Item {
                id: stage
                anchors.fill: parent
                opacity: Math.min(content.enter * 3, 1)

                // the wallpaper, sharp, for the glass to bend; the same picture and clock as the lock screen, so Lock has no seam
                LockBackdrop {
                    id: wall
                    anchors.fill: parent
                    clear: 1
                    visible: !fx.covered
                }
                ShaderEffectSource { id: behind; anchors.fill: parent; sourceItem: wall; visible: false }
                Rectangle { anchors.fill: parent; color: "black"; opacity: 0.22 * (1 - content.leave); visible: !fx.covered }
                LockClock {
                    x: Math.round((parent.width - width) / 2)
                    y: Math.round(parent.height * 0.11 - 24 * (1 - Math.min(1, content.enter * 1.6)))
                    opacity: fx.covered ? 0 : (content.fadeBackdrop ? 1 - content.leave : 1)
                    backdrop: behind
                }

                MouseArea { anchors.fill: parent; onClicked: if (content.chosen < 0) GlobalStates.sessionOpen = false }
                Item {
                    id: content
                    readonly property int pad: 12
                    width: actionRow.width + 2 * pad; height: 112
                    x: Math.round((parent.width - width) / 2)
                    y: Math.round(Math.min(parent.height * 0.52, parent.height - height - 110) + 34 * (1 - Math.min(1, content.enter * 1.4)))
                    opacity: fx.covered ? 0 : Math.min(1, content.enter * 2) * (content.fadeBackdrop ? 1 : 1 - content.leave)      // not visible:false, it keeps the keyboard focus

                    focus: true
                    property int sel: -1
                    property real enter: 0                // 0..1 while opening
                    property real leave: 0                // 0..1 once a capsule has fired
                    property bool fadeBackdrop: true      // false for Lock: the lock screen shows the same blurred wallpaper
                    property int chosen: -1
                    // fx is how the screen goes once the capsule has fired (ExitFx): fade to black, dim under a moon, or CRT off
                    readonly property var hidden: [...(Config.options?.bars?.power?.hidden ?? [])]
                    readonly property var actions: [
                        { id: "logout", icon: "logout", label: "Log out", weight: 0.9, cmd: ["niri", "msg", "action", "quit", "--skip-confirmation"] },
                        { id: "lock", icon: "lock", label: "Lock", weight: 0.6, lock: true, cmd: ["/usr/bin/qs", "ipc", "--pid", String(Quickshell.processId), "call", "lockScreen", "lock"] },
                        { id: "sleep", icon: "bedtime", label: "Sleep", weight: 0.8, cmd: ["sh", "-c", "sleep 1; systemctl suspend"] },
                        { id: "restart", icon: "restart_alt", label: "Restart", weight: 1.3, cmd: ["systemctl", "reboot"] },
                        { id: "off", icon: "power_settings_new", label: "Shut down", weight: 1.6, danger: true, cmd: ["systemctl", "poweroff"] }
                    ].filter(a => !content.hidden.includes(a.id))
                    property string hintText: ""
                    readonly property int near: { for (let i = 0; i < caps.count; i++) if (caps.itemAt(i)?.hovered) return i; return sel }
                    readonly property var at: actions[chosen >= 0 ? chosen : near]
                    // what would be cut off: only said for what ends the session
                    readonly property string warn: !at || !["logout", "restart", "off"].includes(at.id) ? "" : pacman.busy && at.id !== "logout" ? "Updates are being installed. Wait until they are done." : BarTools.recording ? "Your screen recording stops here. Stop it first to be sure it is saved." : ""
                    property bool sent: false

                    // The capsule fired: the others fade away and, except for Lock, its liquid floods the window; the command
                    // goes out when that is over (send), with the window still up, and the window goes later (finish). Lock keeps
                    // the blurred backdrop up until the lock screen is really on screen, so the desktop never flashes between them.
                    function run(i: int): void {
                        if (chosen >= 0) return
                        chosen = i
                        const a = actions[i]
                        fadeBackdrop = !a.lock
                        leaveAnim.duration = a.lock ? 340 : 240
                        leaveAnim.start()
                        if (a.lock) {
                            Quickshell.execDetached(a.cmd.slice())
                            lockWait.start()
                            return
                        }
                        const f = capAt(i).face, p = f.mapToItem(fx, 0, 0), q = f.mapToItem(fx, f.width, f.height)
                        fx.begin(a.id, BarStyle.accent, p.x, p.y, q.x - p.x, q.y - p.y)
                        exitGuard.restart()
                    }
                    function send(): void {
                        if (sent) return
                        sent = true
                        Quickshell.execDetached(actions[chosen].cmd.slice())
                    }
                    function finish(): void {
                        if (!actions[chosen].lock) send()
                        GlobalStates.sessionOpen = false
                    }
                    NumberAnimation on enter { id: enterAnim; from: 0; to: 1; duration: 720; easing.type: Easing.OutCubic; running: true }
                    NumberAnimation { id: leaveAnim; target: content; property: "leave"; from: 0; to: 1; duration: 340; easing.type: Easing.InOutCubic }
                    // If the effect never gets to send the command (no frames are being drawn), send it and close anyway
                    Timer { id: exitGuard; interval: 1600; onTriggered: if (!content.sent) content.finish() }
                    // Lock: close once the lock screen covers us, or after a moment if it never does
                    Timer { id: lockWait; interval: 1500; onTriggered: content.finish() }
                    Connections {
                        target: GlobalStates
                        enabled: content.chosen >= 0 && content.actions[content.chosen].lock === true
                        function onScreenLockedChanged() { if (GlobalStates.screenLocked) { lockWait.stop(); content.finish() } }
                    }

                    function capAt(i: int): var { return caps.itemAt(i) }
                    Keys.onEscapePressed: GlobalStates.sessionOpen = false
                    Keys.onLeftPressed: sel = sel <= 0 ? actions.length - 1 : sel - 1
                    Keys.onRightPressed: sel = (sel + 1) % actions.length
                    // Enter does what the mouse does: hold to fill, let go to drain
                    Keys.onReturnPressed: event => { if (!event.isAutoRepeat && sel >= 0) capAt(sel)?.press() }
                    Keys.onEnterPressed: event => { if (!event.isAutoRepeat && sel >= 0) capAt(sel)?.press() }
                    Keys.onReleased: event => {
                        if (event.isAutoRepeat) return
                        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) { if (sel >= 0) capAt(sel)?.release() }
                    }

                    Component.onCompleted: content.forceActiveFocus()

                    GlassPane { anchors.fill: parent; radius: height / 2; backdrop: behind; frost: 7; color: Qt.alpha(BarStyle.surface, Math.min(BarStyle.solid ? 0.8 : 0.66, BarStyle.glassTint)); origin: Qt.point(content.x, content.y) }
                    MouseArea { anchors.fill: parent }
                    Row {
                        id: actionRow
                        x: content.pad; y: 12; spacing: 6
                        Repeater {
                            id: caps
                            model: content.actions
                            delegate: SessionButton {
                                id: cap
                                required property var modelData
                                required property int index
                                // each tile rises a beat after the one before it
                                readonly property real appear: { const t = Math.max(0, Math.min(1, (content.enter - index * 0.06) / 0.5)); return 1 - Math.pow(1 - t, 3) }
                                icon: modelData.icon
                                danger: modelData.danger === true
                                tone: danger ? "#e5534b" : BarStyle.accent; ink: danger ? "#ffffff" : BarStyle.onAccent
                                weight: modelData.weight ?? 1
                                selected: content.sel === index
                                opacity: appear
                                transform: Translate { y: (1 - cap.appear) * 26 }
                                onHoveredChanged: if (hovered) content.sel = -1
                                onActivated: content.run(index)
                                onTapped: { content.hintText = "Keep holding"; hintReset.restart() }
                            }
                        }
                    }
                    // the name of the one you are on, right under it; a warning takes the middle
                    BarText {
                        id: nameLine
                        readonly property int one: content.chosen >= 0 ? content.chosen : content.near
                        property int last: 0
                        onOneChanged: if (one >= 0) last = one
                        readonly property bool wide: content.warn !== ""
                        text: content.warn || content.hintText || (content.actions[last]?.label ?? "")
                        opacity: one >= 0 || wide ? 1 : 0
                        Behavior on opacity { NumberAnimation { duration: BarStyle.motionFast } }
                        x: Math.round(wide ? (parent.width - width) / 2 : content.pad + last * (88 + actionRow.spacing) + 44 - width / 2)
                        Behavior on x { enabled: !nameLine.wide; NumberAnimation { duration: BarStyle.motionNormal; easing.type: Easing.OutCubic } }
                        y: parent.height + 18
                        font.pixelSize: BarStyle.px(18); font.weight: Font.DemiBold; color: wide ? BarStyle.warning : "#ffffff"; style: Text.Raised; styleColor: "#80000000"
                    }
                    Timer { id: hintReset; interval: 1800; onTriggered: content.hintText = "" }
                }

                // On top of everything: the liquid of the fired capsule flooding the window, and what follows it
                ExitFx {
                    id: fx
                    anchors.fill: parent
                    onFire: content.send()
                    onFinished: content.finish()
                }
            }
        }
    }

    IpcHandler {
        target: "sessionScreen"
        function toggle(): void { GlobalStates.sessionOpen = !GlobalStates.sessionOpen }
        function open(): void { GlobalStates.sessionOpen = true }
        function close(): void { GlobalStates.sessionOpen = false }
    }
}
