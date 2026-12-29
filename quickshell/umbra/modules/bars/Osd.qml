pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs
import qs.services
import qs.modules.common

// One pill for volume, brightness, the microphone and Caps Lock: it appears on the screen you are working on and changes
// shape from one to the other. The level is liquid and moves with the song; drag it, scroll on it, press the speaker to
// mute. `ipc call osd display <kind> [percent]` shows one for testing.
Scope {
    id: root

    readonly property var options: Config.options?.bars?.osd ?? ({})
    readonly property bool enabled: options.enable ?? true
    readonly property string position: ["top", "side"].includes(options.position) ? options.position : "bottom"
    readonly property int timeout: options.timeout ?? 1500

    // What it shows right now: volume, brightness (a level), mic, caps or plain (something is on or off).
    property string kind: "volume"
    property real value: 0           // 0..1; for a switch 1 is on
    property string text: ""
    property string detail: ""       // under the level: which speaker
    property bool muted: false
    property bool shown: false
    property real lift: 0            // the dock is in use: the pill stands on top of it
    Binding { target: BarState; property: "pillLow"; value: root.shown && root.position === "bottom" && root.lift === 0 }
    Binding { target: BarState; property: "pillRaised"; value: root.shown && root.lift > 0 }
    property bool warm: false        // quiet for the first moments, while services report their state

    // Nothing is shown while the user is already looking at a slider or the screen is covered.
    readonly property bool quiet: BarState.sidebar !== "" || GlobalStates.barPopup !== null || NiriService.inOverview || GlobalStates.screenLocked

    Timer { interval: 3000; running: true; onTriggered: root.warm = true }
    Timer { id: hide; interval: root.timeout; onTriggered: root.shown = false }

    function show(kind: string, value: real, text: string, detail: string): void {
        if (!root.enabled || !root.warm || root.quiet) return
        root.kind = kind; root.value = value; root.text = text; root.detail = detail
        if (!root.shown) root.lift = root.position === "bottom" ? BarState.dockHeld : 0
        root.shown = true
        root.changed()
        hide.restart()
    }
    signal changed()

    function showVolume(): void {
        const a = Audio.sink?.audio
        if (!a) return
        root.muted = a.muted || (a.volume ?? 0) <= 0
        root.show("volume", a.muted ? 0 : Math.min(1, a.volume ?? 0), a.muted ? "Muted" : Math.round((a.volume ?? 0) * 100) + "%", Audio.friendlyDeviceName(Audio.sink))
    }
    function showBrightness(): void {
        const m = Brightness.monitors[0]
        if (m) root.show("brightness", m.brightness, Math.round(m.brightness * 100) + "%", "Brightness")
    }
    function showMic(): void {
        const muted = Audio.source?.audio?.muted ?? false
        root.show("mic", muted ? 0 : 1, muted ? "Microphone muted" : "Microphone on", "")
    }
    // dragged with the pointer or a finger
    function put(v: real): void {
        v = Math.max(0, Math.min(1, v))
        if (kind === "volume") { if (Audio.sink?.audio?.muted && v > 0) Audio.sink.audio.muted = false; Audio.setSinkVolume(Math.round(v * 100) / 100) }
        else if (kind === "brightness") Brightness.monitors[0]?.setBrightness(Math.max(0.01, v))
    }
    function flip(): void {
        if (kind === "volume") Audio.toggleMute()
        else if (kind === "mic") Audio.toggleMicMute()
    }

    Connections { target: Audio.sink?.audio ?? null; function onVolumeChanged(): void { root.showVolume() } function onMutedChanged(): void { root.showVolume() } }
    Connections { target: Audio.source?.audio ?? null; function onMutedChanged(): void { root.showMic() } }
    Connections { target: Brightness; function onBrightnessChanged(): void { root.showBrightness() } }
    Connections { target: CapsLock; function onTurned(on: bool): void { root.show("caps", on ? 1 : 0, on ? "Caps Lock on" : "Caps Lock off", "") } }
    Component.onCompleted: CapsLock.look()

    IpcHandler {
        target: "osd"
        function display(kind: string, percent: string): void {
            const p = Math.max(0, Math.min(100, parseInt(percent))) / 100
            const wasWarm = root.warm
            root.warm = true
            const n = isNaN(p) ? 0.5 : p
            root.muted = false
            if (kind === "volume") root.show("volume", n, Math.round(n * 100) + "%", Audio.friendlyDeviceName(Audio.sink))
            else if (kind === "brightness") root.show("brightness", n, Math.round(n * 100) + "%", "Brightness")
            else if (kind === "mic") root.show("mic", percent === "1" ? 1 : 0, percent === "1" ? "Microphone on" : "Microphone muted", "")
            else if (kind === "caps") { BarState.capsOn = percent !== "0"; root.show("caps", percent !== "0" ? 1 : 0, percent !== "0" ? "Caps Lock on" : "Caps Lock off", "") }
            root.warm = wasWarm
        }
    }

    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: win
            required property var modelData
            readonly property bool mine: Quickshell.screens.length < 2 || win.modelData.name === NiriService.currentOutput

            screen: modelData
            visible: win.mine && (root.shown || pill.out > 0.01)
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            readonly property bool upright: root.position === "side"
            implicitWidth: upright ? 110 : 420
            implicitHeight: upright ? 380 : 110 + root.lift
            anchors { top: root.position === "top"; bottom: root.position === "bottom"; right: win.upright }
            WlrLayershell.namespace: "quickshell:umbra-osd"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            mask: Region { item: root.shown ? pill : null }              // only the pill itself takes the pointer
            BackgroundEffect.blurRegion: Region { item: BarStyle.blur && pill.visible ? pill : null; radius: pill.round }

            // one pill for all of it: it changes shape instead of closing and opening. It slides in from its edge.
            Item {
                id: pill
                readonly property bool level: root.kind === "volume" || root.kind === "brightness"
                property real out: root.shown ? 1 : 0
                Behavior on out { NumberAnimation { duration: BarStyle.ms(root.shown ? 300 : 170); easing.type: root.shown ? BarStyle.settle : Easing.InCubic; easing.overshoot: 1.1 } }
                readonly property real there: Math.max(0, Math.min(1, out))
                readonly property real round: Math.min(BarStyle.radiusPane + 4, Math.min(width, height) / 2)
                width: win.upright ? 60 : level ? 304 : Math.round(words.implicitWidth + 88)
                height: win.upright ? (level ? 264 : 60) : 60
                Behavior on width { enabled: pill.there > 0.5; NumberAnimation { duration: BarStyle.ms(260); easing.type: BarStyle.settle; easing.overshoot: 1 } }
                Behavior on height { enabled: pill.there > 0.5; NumberAnimation { duration: BarStyle.ms(260); easing.type: BarStyle.settle; easing.overshoot: 1 } }
                x: win.upright ? win.width - (width + 18) * out : Math.round((win.width - width) / 2)
                y: win.upright ? Math.round((win.height - height) / 2) : root.position === "top" ? BarStyle.underBar + 10 - (1 - out) * (height + BarStyle.underBar + 10) : win.height - root.lift - (height + 26) * out
                opacity: Math.min(1, there * 2.5)
                visible: out > 0.01

                GlassPane { anchors.fill: parent; radius: pill.round }

                // the song moves the front of the level; without one a change makes it slosh and come to rest
                SoundLevels { id: ear; live: root.shown && win.mine && root.kind === "volume" && NowPlaying.isPlaying && !root.muted }
                property real slosh: 0
                property real clock: 0
                FrameAnimation { running: pill.visible && pill.level && (pill.slosh > 0 || ear.loud > 0); onTriggered: pill.clock += Math.min(0.05, frameTime) }
                NumberAnimation { id: still; target: pill; property: "slosh"; from: 1; to: 0; duration: BarStyle.ms(900); easing.type: Easing.OutCubic }
                property real shownLevel: Math.max(0, Math.min(1, root.value))
                Behavior on shownLevel { enabled: !grip.pressed && pill.there > 0; NumberAnimation { duration: BarStyle.ms(180); easing.type: Easing.OutCubic } }
                Connections { target: root; function onChanged(): void { if (pill.level) still.restart(); else turn.restart() } }

                ShaderEffect {
                    anchors { fill: parent; margins: 5 }
                    opacity: pill.level ? 1 : 0
                    visible: opacity > 0
                    Behavior on opacity { NumberAnimation { duration: BarStyle.motionNormal } }
                    property vector2d itemSize: Qt.vector2d(width, height)
                    property color toneA: Qt.hsva(BarStyle.accent.hsvHue, Math.min(1, BarStyle.accent.hsvSaturation * 1.7), BarStyle.accent.hsvValue * 0.5, 1)
                    property color toneB: Qt.hsva(BarStyle.accent.hsvHue, Math.min(1, BarStyle.accent.hsvSaturation * 1.45), BarStyle.accent.hsvValue * 0.86, 1)
                    property vector4d params: Qt.vector4d(pill.shownLevel, 0.6 + 3.4 * pill.slosh + 9 * Math.min(1, ear.loud * 1.6), pill.clock, Math.max(0, pill.round - 5))
                    property vector4d more: Qt.vector4d(win.upright ? 1 : 0, 0.95, 0, 0)
                    fragmentShader: Qt.resolvedUrl("shaders/liquid.frag.qsb")
                }

                // the sign: a speaker, a sun whose rays grow, or a switch that turns over
                Item {
                    id: sign
                    width: 44; height: 44
                    x: 8; y: win.upright ? pill.height - 52 : 8
                    BarIcon { visible: root.kind === "volume"; anchors.centerIn: parent; name: root.muted ? "volume_off" : root.value < 0.5 ? "volume_down" : "volume_up"; size: 24; fill: 1 }
                    Item {
                        visible: root.kind === "brightness"; anchors.centerIn: parent; width: 32; height: 32; rotation: 45 * pill.shownLevel
                        Rectangle { anchors.centerIn: parent; width: 11 + 3 * pill.shownLevel; height: width; radius: width / 2; color: BarStyle.text }
                        Repeater {
                            model: 8
                            Item {
                                required property int index
                                anchors.centerIn: parent; rotation: index * 45
                                Rectangle { x: -1.25; y: -10 - height; width: 2.5; height: 1.5 + 4.5 * pill.shownLevel; radius: 1.25; color: BarStyle.text }
                            }
                        }
                    }
                    Rectangle {
                        id: coin
                        visible: !pill.level
                        anchors.fill: parent; radius: 22
                        property bool lit: false                       // which side is up; changes halfway through the turn
                        property real angle: 0
                        color: lit ? BarStyle.accent : BarStyle.cardHigh
                        transform: Rotation { origin.x: 22; origin.y: 22; axis { x: 0; y: 1; z: 0 } angle: coin.angle }
                        BarIcon { visible: root.kind === "mic"; anchors.centerIn: parent; name: coin.lit ? "mic" : "mic_off"; size: 24; fill: 1; color: coin.lit ? BarStyle.inkOnAccent : BarStyle.text }
                        BarText { visible: root.kind === "caps"; anchors.centerIn: parent; text: coin.lit ? "A" : "a"; font.pixelSize: 22; font.weight: Font.Bold; color: coin.lit ? BarStyle.inkOnAccent : BarStyle.text }
                        SequentialAnimation {
                            id: turn
                            NumberAnimation { target: coin; property: "angle"; from: 0; to: 90; duration: BarStyle.ms(130); easing.type: Easing.InQuad }
                            ScriptAction { script: { coin.lit = root.value > 0.5; coin.angle = -90 } }
                            NumberAnimation { target: coin; property: "angle"; to: 0; duration: BarStyle.ms(260); easing.type: BarStyle.settle; easing.overshoot: 2 }
                        }
                    }
                }

                // lying: which speaker, and the number at the end. Upright: only the number, on top.
                BarText { visible: pill.level && !win.upright; x: 58; width: pill.width - x - 78; anchors.verticalCenter: parent.verticalCenter; elide: Text.ElideRight; text: root.detail; font.weight: Font.Medium }
                Item {
                    visible: pill.level
                    readonly property bool number: /^\d+%$/.test(root.text)
                    width: number ? digits.implicitWidth : word.implicitWidth; height: 24
                    x: win.upright ? (pill.width - width) / 2 : pill.width - width - 22; y: win.upright ? 16 : 18
                    RollingNumber { id: digits; visible: parent.number; anchors.verticalCenter: parent.verticalCenter; value: parseInt(root.text) || 0; pixelSize: BarStyle.px(win.upright ? 16 : 18); weight: Font.Bold }
                    BarText { id: word; visible: !parent.number; anchors.verticalCenter: parent.verticalCenter; text: root.text; font.pixelSize: BarStyle.px(win.upright ? 11 : 15); font.weight: Font.Bold }
                }
                BarText { id: words; visible: !pill.level && !win.upright; x: 64; anchors.verticalCenter: parent.verticalCenter; text: pill.level ? "" : root.text; font.pixelSize: BarStyle.px(15); font.weight: Font.DemiBold }

                MouseArea {
                    id: grip
                    anchors.fill: parent; hoverEnabled: true; preventStealing: true; cursorShape: Qt.PointingHandCursor
                    property real from: 0
                    property real at: 0
                    property bool dragged: false
                    onPressed: m => { from = win.upright ? m.y : m.x; at = root.value; dragged = false; hide.stop() }
                    onPositionChanged: m => {
                        if (!pressed) { hide.restart(); return }       // moving over it keeps it, resting there does not
                        if (!pill.level) return
                        const by = win.upright ? from - m.y : m.x - from
                        if (Math.abs(by) > 4) dragged = true
                        if (dragged) root.put(at + by / (win.upright ? pill.height : pill.width))
                    }
                    // a press beside the sign goes there, on the sign it mutes
                    onReleased: m => {
                        const onSign = win.upright ? m.y > pill.height - 56 : m.x < 56
                        if (!dragged) { if (!pill.level || onSign) root.flip(); else root.put(win.upright ? 1 - m.y / pill.height : m.x / pill.width) }
                        hide.restart()
                    }
                    onWheel: w => root.put(root.value + (w.angleDelta.y > 0 ? 0.02 : -0.02))
                }
            }
        }
    }
}
