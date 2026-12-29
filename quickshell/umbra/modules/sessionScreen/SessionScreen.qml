pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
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

    // One tile of the menu. Hold it (mouse, finger or Enter) and it fills with liquid; when it is full the action runs.
    // Letting go drains it again. The heavier the action, the longer the hold. The hold-to-confirm idea is ilyamiro's
    // (serpantinum), the liquid shader is from the Material You theme by Darkkal44 (MIT).
    component Face: Item {
        property string icon
        property string label
        property color look
        width: 164; height: 184
        BarIcon { anchors.horizontalCenter: parent.horizontalCenter; y: 48; name: parent.icon; size: 48; fill: 1; color: parent.look }
        BarText { anchors.horizontalCenter: parent.horizontalCenter; y: 124; text: parent.label; font.pixelSize: BarStyle.px(16); font.weight: Font.Bold; color: parent.look }
    }
    component SessionButton: Item {
        id: sb
        required property string icon
        required property string label
        property color tone: BarStyle.accent
        property color ink: BarStyle.onAccent
        property bool danger: false
        property real weight: 1
        property bool selected: false
        readonly property alias level: hold.level
        readonly property bool lit: hold.resting || hold.holding
        readonly property alias hovered: hold.hovered
        readonly property alias face: tile
        signal activated()
        signal tapped()
        function press(): void { hold.keyDown() }
        function release(): void { hold.keyUp() }
        // the liquid only shows while it is held; resting on it tints the tile
        readonly property real fill: hold.fired ? 1 : Math.max(0, (hold.level - 0.5) * 2)
        width: 164; height: 184

        Rectangle {
            id: tile
            anchors.fill: parent
            property real bob: 0
            radius: BarStyle.radiusXL
            color: sb.lit ? sb.danger ? Qt.alpha(sb.tone, 0.45) : Qt.tint(BarStyle.cardHigh, Qt.alpha(sb.tone, 0.24)) : BarStyle.card
            border.width: sb.lit ? 2 : 0; border.color: Qt.alpha(sb.tone, 0.8)
            Behavior on color { ColorAnimation { duration: BarStyle.motionFast } }
            transform: Translate { y: tile.bob - (sb.lit ? 5 : 0) }
            scale: hold.holding ? 0.97 : sb.lit ? 1.04 : 1
            Behavior on scale { NumberAnimation { duration: BarStyle.motionNormal; easing.type: Easing.OutBack } }
            ShaderEffect {
                anchors.fill: parent; visible: sb.fill > 0.001
                property real radius: tile.radius
                property real fillLevel: sb.fill
                property real waveAmp: sb.fill < 0.99 ? Math.min(12, height * sb.fill, height * (1 - sb.fill)) : 0
                property vector2d itemSize: Qt.vector2d(width, height)
                property real phase: 0
                property real vertical: 1
                property color color1: Qt.darker(sb.tone, 1.15)
                property color color2: sb.tone
                property vector4d params: Qt.vector4d(1, 0, 0, 0)
                fragmentShader: Qt.resolvedUrl("fluid_wave.frag.qsb")
                NumberAnimation on phase { running: sb.fill > 0 && sb.fill < 1; loops: Animation.Infinite; from: 0; to: Math.PI * 2; duration: 800 }
            }
            Face { icon: sb.icon; label: sb.label; look: sb.danger && !sb.lit ? sb.tone : BarStyle.text }
            // the same again in the dark colour, only where the liquid is
            Item { anchors { left: parent.left; right: parent.right; bottom: parent.bottom } height: parent.height * sb.fill; clip: true; Face { icon: sb.icon; label: sb.label; y: parent.height - height; look: sb.ink } }
        }
        // a quick tap only nudges the tile: it does nothing until it is held
        SequentialAnimation {
            id: nudge
            NumberAnimation { target: tile; property: "bob"; to: -9; duration: 110; easing.type: Easing.OutQuad }
            NumberAnimation { target: tile; property: "bob"; to: 0; duration: 380; easing.type: Easing.OutBounce }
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
                    readonly property int pad: 28
                    width: actionRow.width + 2 * pad; height: 380
                    x: Math.round((parent.width - width) / 2)
                    y: Math.round(Math.min(parent.height * 0.46, parent.height - height - 32) + 34 * (1 - Math.min(1, content.enter * 1.4)))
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
                        { id: "logout", icon: "logout", label: "Log out", weight: 0.9, says: "Closes your apps and goes back to the login screen", cmd: ["niri", "msg", "action", "quit", "--skip-confirmation"] },
                        { id: "lock", icon: "lock", label: "Lock", weight: 0.6, lock: true, says: "Your apps stay open behind the lock screen", cmd: ["/usr/bin/qs", "ipc", "--pid", String(Quickshell.processId), "call", "lockScreen", "lock"] },
                        { id: "sleep", icon: "bedtime", label: "Sleep", weight: 0.8, says: "Pauses everything and uses almost no battery", cmd: ["sh", "-c", "sleep 1; systemctl suspend"] },
                        { id: "restart", icon: "restart_alt", label: "Restart", weight: 1.3, says: "Closes your apps and starts the laptop again", cmd: ["systemctl", "reboot"] },
                        { id: "off", icon: "power_settings_new", label: "Shut down", weight: 1.6, danger: true, says: "Closes your apps and turns the laptop off", cmd: ["systemctl", "poweroff"] }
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

                    GlassPane { anchors.fill: parent; radius: BarStyle.radiusPane; backdrop: behind; frost: 7; color: Qt.alpha(BarStyle.surface, Math.min(BarStyle.solid ? 0.8 : 0.66, BarStyle.glassTint)); origin: Qt.point(content.x, content.y) }
                    MouseArea { anchors.fill: parent }
                    LockAvatar { id: face; x: content.pad; y: 24; size: 56 }
                    Column {
                        x: content.pad + 72; anchors.verticalCenter: face.verticalCenter
                        BarText { text: Config.options?.account?.name || SystemInfo.displayName; font.family: BarStyle.displayFont; font.pixelSize: BarStyle.px(20); font.weight: Font.Bold }
                        BarText { text: "Up " + DateTime.uptime; color: BarStyle.subtext }
                    }
                    PanelButton { anchors { right: parent.right; rightMargin: content.pad - 6; verticalCenter: face.verticalCenter } tone: "plain"; size: 40; radius: 20; iconSize: 22; icon: "close"; onTapped: GlobalStates.sessionOpen = false }
                    Row {
                        id: actionRow
                        x: content.pad; y: 104; spacing: 14
                        Repeater {
                            id: caps
                            model: content.actions
                            delegate: SessionButton {
                                id: cap
                                required property var modelData
                                required property int index
                                // each tile rises a beat after the one before it
                                readonly property real appear: { const t = Math.max(0, Math.min(1, (content.enter - index * 0.06) / 0.5)); return 1 - Math.pow(1 - t, 3) }
                                icon: modelData.icon; label: modelData.label
                                danger: modelData.danger === true
                                tone: danger ? "#e5534b" : BarStyle.accent; ink: danger ? "#ffffff" : BarStyle.onAccent
                                weight: modelData.weight ?? 1
                                selected: content.sel === index
                                opacity: appear
                                transform: Translate { y: (1 - cap.appear) * 26 }
                                onHoveredChanged: if (hovered) content.sel = -1
                                onActivated: content.run(index)
                                onTapped: { content.hintText = "Keep holding to " + modelData.label.toLowerCase(); hintReset.restart() }
                            }
                        }
                    }
                    // one line: what the tile under the pointer does, or what would go wrong
                    BarText {
                        id: says
                        x: content.pad; width: parent.width - 2 * content.pad; horizontalAlignment: Text.AlignHCenter
                        y: 104 + 184 + Math.round((content.height - 288 - height) / 2)
                        text: content.warn || content.hintText || (content.at ? content.at.says : "Hold a tile until it is full")
                        font.pixelSize: BarStyle.px(15); color: content.warn ? BarStyle.warning : BarStyle.subtext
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
