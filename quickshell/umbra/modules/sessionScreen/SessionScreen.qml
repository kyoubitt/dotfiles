pragma ComponentBehavior: Bound
import QtQuick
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
import qs.modules.bars.ilya as Ilya

Scope {
    id: root

    // A round lens of clear glass, after ilyamiro's power actions (serpantinum, AGPL-3.0), with the liquid of the Material You
    // theme by Darkkal44 (MIT). Hold it (mouse, finger or Enter) and a wave fills it; when it is full the action runs. Letting
    // go drains it. The heavier the action, the longer the hold.
    component SessionButton: Item {
        id: sb
        required property string icon
        required property string label
        required property ShaderEffectSource backdrop
        property point origin                   // of this lens, on the backdrop
        property color tone: BarStyle.accent
        property color ink: BarStyle.inkOnAccent
        property real weight: 1
        property bool selected: false
        readonly property real level: hold.level
        readonly property bool lit: hold.resting || hold.level > 0.001
        readonly property alias hovered: hold.hovered
        readonly property alias face: lens      // where the exit effect starts from
        signal activated()
        signal tapped()
        function press(): void { hold.keyDown() }
        function release(): void { hold.keyUp() }
        width: 128; height: 128 + 40

        Item {
            id: lens
            property real bob: 0
            width: 128; height: 128
            transform: Translate { y: lens.bob }
            scale: hold.holding ? 0.97 : sb.lit ? 1.04 : 1
            Behavior on scale { NumberAnimation { duration: BarStyle.motionNormal; easing.type: Easing.OutBack } }
            GlassPane {
                anchors.fill: parent; radius: 64; backdrop: sb.backdrop; origin: Qt.point(sb.origin.x, sb.origin.y + lens.bob)
                bevel: 46; bend: 62; frost: 1.5
                color: Qt.alpha(BarStyle.surface, sb.lit ? 0.14 : 0.34)
                Behavior on color { ColorAnimation { duration: BarStyle.motionFast } }
            }
            ShaderEffect {
                anchors.fill: parent; visible: sb.level > 0.001
                property real radius: 64
                property real fillLevel: sb.level
                property real waveAmp: sb.level < 0.99 ? Math.min(14, 128 * sb.level, 128 * (1 - sb.level)) * Math.sin(sb.level * Math.PI) : 0
                property vector2d itemSize: Qt.vector2d(width, height)
                property real phase: 0
                property real vertical: 1
                property color color1: Qt.darker(sb.tone, 1.12)
                property color color2: sb.tone
                property vector4d params: Qt.vector4d(1, 0, 0, 0)
                fragmentShader: Qt.resolvedUrl("fluid_wave.frag.qsb")
                NumberAnimation on phase { running: sb.level > 0 && sb.level < 1; loops: Animation.Infinite; from: 0; to: Math.PI * 2; duration: 800 }
            }
            // the rim again, over the liquid: it is inside the glass
            GlassPane { anchors.fill: parent; radius: 64; bevel: 46; color: "transparent"; visible: sb.level > 0.001 }
            Rectangle { anchors.fill: parent; radius: 64; color: "#ffffff"; opacity: 0; NumberAnimation on opacity { id: flash; running: false; from: 0.6; to: 0; duration: 420; easing.type: Easing.OutExpo } }
            BarIcon { anchors.centerIn: parent; name: sb.icon; size: 42; fill: 1; color: "#ffffff" }
            // the same icon in the dark colour, only where the liquid is
            Item {
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                height: 128 * sb.level; clip: true
                BarIcon { x: (128 - width) / 2; y: (128 - height) / 2 - (128 - parent.height); name: sb.icon; size: 42; fill: 1; color: sb.ink }
            }
        }
        BarText { anchors.horizontalCenter: parent.horizontalCenter; y: 128 + 16; text: sb.label; color: "#ffffff"; font.pixelSize: BarStyle.px(16); font.weight: Font.Bold; style: Text.Raised; styleColor: "#80000000" }

        // a quick tap only nudges it: it does nothing until it is held
        SequentialAnimation {
            id: nudge
            NumberAnimation { target: lens; property: "bob"; to: -9; duration: 90; easing.type: Easing.OutQuad }
            NumberAnimation { target: lens; property: "bob"; to: 0; duration: 340; easing.type: Easing.OutBounce }
        }
        HoldLogic {
            id: hold
            onHoldingChanged: if (holding && !fired) Ilya.Sounds.charge(); else Ilya.Sounds.chargeEnd()
            onFiredChanged: if (fired) { Ilya.Sounds.chargeEnd(); Ilya.Sounds.power("full") }
            width: 128; height: 128
            weight: sb.weight
            base: Math.max(0.2, (Config.options?.bars?.power?.hold ?? 650) / 1000 - 0.1)
            selected: sb.selected
            onActivated: { flash.restart(); sb.activated() }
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
                opacity: Math.min(content.enter * 2.5, 1)

                // the wallpaper, sharp, for the glass to bend; the same picture and clock as the lock screen, so Lock has no seam
                LockBackdrop {
                    id: wall
                    bare: true
                    anchors.fill: parent
                    visible: !fx.covered
                }
                ShaderEffectSource { id: behind; anchors.fill: parent; sourceItem: wall; visible: false }
                Rectangle { anchors.fill: parent; color: "black"; opacity: 0.36 * (1 - content.leave); visible: !fx.covered }
                LockClock {
                    k: Math.max(0.3, Math.min(parent.height / 1080, parent.width / 560))
                    x: Math.round((parent.width - width) / 2)
                    y: Math.round(parent.height * 0.11 - 24 * (1 - Math.min(1, content.enter * 1.6)))
                    opacity: fx.covered ? 0 : (content.fadeBackdrop ? 1 - content.leave : 1)
                }

                MouseArea { anchors.fill: parent; onClicked: if (content.chosen < 0) GlobalStates.sessionOpen = false }
                Item {
                    id: content
                    width: actionRow.width; height: 168
                    x: Math.round((parent.width - width) / 2)
                    y: Math.round(Math.min(parent.height * 0.54, parent.height - height - 100))
                    opacity: fx.covered ? 0 : 1      // not visible:false, it keeps the keyboard focus

                    focus: true
                    property int sel: -1
                    property real enter: 0                // 0..1 while opening
                    property real leave: 0                // 0..1 once a capsule has fired
                    property bool fadeBackdrop: true      // false for Lock: the lock screen shows the same blurred wallpaper
                    property int chosen: -1
                    // fx is how the screen goes once the capsule has fired (ExitFx): fade to black, dim under a moon, or CRT off
                    readonly property var hidden: [...(Config.options?.bars?.power?.hidden ?? [])]
                    readonly property var actions: [
                        { id: "logout", icon: "logout", label: "Log out", tells: "Closes your windows and goes to the login screen", weight: 0.9, cmd: ["niri", "msg", "action", "quit", "--skip-confirmation"] },
                        { id: "lock", icon: "lock", label: "Lock", tells: "Your windows stay open", weight: 0.6, lock: true, cmd: ["/usr/bin/qs", "ipc", "--pid", String(Quickshell.processId), "call", "lockScreen", "lock"] },
                        { id: "sleep", icon: "bedtime", label: "Sleep", tells: "Your windows stay open, and it uses almost no battery", weight: 0.8, cmd: ["systemctl", "suspend"] },
                        { id: "restart", icon: "restart_alt", label: "Restart", tells: "Closes everything and starts again", weight: 1.3, cmd: ["systemctl", "reboot"] },
                        { id: "off", icon: "power_settings_new", label: "Shut down", tells: "Closes everything and turns off", weight: 1.6, danger: true, cmd: ["systemctl", "poweroff"] }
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
                        fx.begin(a.id, BarStyle.accent)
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
                    NumberAnimation on enter { id: enterAnim; from: 0; to: 1; duration: BarStyle.motionNormal; running: true }
                    NumberAnimation { id: leaveAnim; target: content; property: "leave"; from: 0; to: 1; duration: 340; easing.type: Easing.InOutCubic }
                    // If the effect never gets to send the command (no frames are being drawn), send it and close anyway
                    Timer { id: exitGuard; interval: fx.fireAt + 700; onTriggered: if (!content.sent) content.finish() }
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

                    Row {
                        id: actionRow
                        spacing: 36
                        Repeater {
                            id: caps
                            model: content.actions
                            delegate: SessionButton {
                                id: cap
                                required property var modelData
                                required property int index
                                // each lens rises a beat after the one before it
                                readonly property real appear: { const t = Math.max(0, Math.min(1, (content.enter - index * 0.07) / 0.7)); return 1 - Math.pow(1 - t, 3) }
                                readonly property real down: (1 - appear) * 30
                                readonly property bool chosen: content.chosen === index
                                icon: modelData.icon; label: modelData.label
                                backdrop: behind; origin: Qt.point(content.x + x, content.y + down)
                                tone: modelData.danger ? "#e5534b" : BarStyle.accent; ink: modelData.danger ? "#ffffff" : BarStyle.inkOnAccent
                                weight: modelData.weight ?? 1
                                selected: content.sel === index
                                opacity: appear * (chosen && content.fadeBackdrop ? 1 : 1 - content.leave)
                                transform: Translate { y: cap.down }
                                onHoveredChanged: if (hovered) content.sel = -1
                                onActivated: content.run(index)
                                onTapped: { content.hintText = "Keep holding to " + modelData.label.toLowerCase(); hintReset.restart() }
                            }
                        }
                    }
                    BarText {
                        anchors.horizontalCenter: parent.horizontalCenter; y: parent.height + 34
                        text: content.warn || content.hintText || content.at?.tells || "Hold a button to use it"
                        opacity: content.enter * (1 - content.leave)
                        font.pixelSize: BarStyle.px(15); font.weight: content.warn !== "" ? Font.DemiBold : Font.Medium; color: content.warn !== "" ? BarStyle.warning : "#ffffff"; style: Text.Raised; styleColor: "#80000000"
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
