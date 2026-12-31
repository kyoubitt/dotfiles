pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets
import qs
import qs.services
import qs.modules.common
import "ilya" as Ilya

// One pill for volume, brightness, the microphone and Caps Lock: it appears on the screen you are working on and changes
// shape from one to the other. The level is a thin line, like Orbit's; drag it, scroll on it, press the speaker to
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
    readonly property string output: Ilya.Audio.friendlyName(Audio.sink) || "Volume"      // Headphones, not what its chip is called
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
    // music plays: the volume shows its cover and title instead of the speaker's name
    readonly property var track: kind === "volume" && (options.song ?? true) && NowPlaying.isPlaying && (NowPlaying.activeTrack?.title ?? "") !== "" ? NowPlaying.activeTrack : null
    readonly property string speaker: muted ? "volume_off" : value < 0.5 ? "volume_down" : "volume_up"

    function showVolume(): void {
        const a = Audio.sink?.audio
        if (!a) return
        root.muted = a.muted || (a.volume ?? 0) <= 0
        root.show("volume", a.muted ? 0 : Math.min(1, a.volume ?? 0), a.muted ? "Muted" : Math.round((a.volume ?? 0) * 100) + "%", root.output)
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

    Connections { target: Audio.sink?.audio ?? null; function onVolumeChanged(): void { if (LevelKeys.kind !== "volume") root.showVolume() } function onMutedChanged(): void { root.showVolume() } }
    Connections { target: Audio.source?.audio ?? null; function onMutedChanged(): void { root.showMic() } }
    Connections { target: Brightness; function onBrightnessChanged(): void { if (LevelKeys.kind !== "brightness") root.showBrightness() } }
    // a key: the pill moves with the level itself, frame by frame
    Connections {
        target: LevelKeys
        function onMoved(): void {
            if (LevelKeys.kind === "volume") root.muted = (LevelKeys.sink?.muted ?? false) || LevelKeys.goal <= 0
            root.show(LevelKeys.kind, LevelKeys.value, Math.round(LevelKeys.value * 100) + "%", LevelKeys.kind === "volume" ? root.output : "Brightness")
        }
    }
    readonly property bool gliding: LevelKeys.kind !== ""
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
            if (kind === "volume") root.show("volume", n, Math.round(n * 100) + "%", root.output)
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
            implicitHeight: upright ? 380 : root.position === "top" ? BarStyle.underBar + 90 : 110 + root.lift
            anchors { top: root.position === "top"; bottom: root.position === "bottom"; right: win.upright }
            WlrLayershell.namespace: "quickshell:umbra-osd"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            mask: Region { item: root.shown ? pill : null }              // only the pill itself takes the pointer
            // it brings its own softened wallpaper: the corners stay smooth over a window
            SoftWallpaper { id: wall; screen: Qt.size(win.modelData.width, win.modelData.height); on: BarStyle.blur }

            // one pill for all of it: it changes shape instead of closing and opening. It fades in where it stands.
            Item {
                id: pill
                readonly property bool level: root.kind === "volume" || root.kind === "brightness"
                property real out: root.shown ? 1 : 0
                Behavior on out { NumberAnimation { duration: BarStyle.ms(root.shown ? 300 : 170); easing.type: root.shown ? BarStyle.settle : Easing.InCubic; easing.overshoot: 1.1 } }
                readonly property real there: Math.max(0, Math.min(1, out))
                readonly property real round: BarStyle.radiusLarge
                width: win.upright ? 60 : level ? 304 : Math.round(words.implicitWidth + 80)
                height: win.upright ? (level ? 264 : 60) : 60
                Behavior on width { enabled: pill.there > 0.5; NumberAnimation { duration: BarStyle.ms(260); easing.type: BarStyle.settle; easing.overshoot: 1 } }
                Behavior on height { enabled: pill.there > 0.5; NumberAnimation { duration: BarStyle.ms(260); easing.type: BarStyle.settle; easing.overshoot: 1 } }
                x: win.upright ? win.width - width - 18 : Math.round((win.width - width) / 2)
                y: win.upright ? Math.round((win.height - height) / 2) : root.position === "top" ? BarStyle.underBar + 10 : win.height - root.lift - height - 26
                opacity: there
                visible: out > 0.01

                GlassPane {
                    anchors.fill: parent; radius: pill.round; color: BarStyle.glassPill; bend: 0; backdrop: wall.ready ? wall : null
                    origin: Qt.point(pill.x + (win.upright ? wall.width - win.width : (wall.width - win.width) / 2), pill.y + (win.upright ? (wall.height - win.height) / 2 : root.position === "top" ? 0 : wall.height - win.height))
                }

                property real shownLevel: Math.max(0, Math.min(1, root.value))
                Behavior on shownLevel { enabled: !grip.pressed && !root.gliding && pill.there > 0; NumberAnimation { duration: BarStyle.ms(180); easing.type: Easing.OutCubic } }
                Connections { target: root; function onChanged(): void { if (!pill.level) turn.restart() } }

                // the level: Orbit's line
                Item {
                    id: track
                    readonly property bool lit: grip.containsMouse || grip.pressed
                    visible: pill.level
                    x: win.upright ? (pill.width - 6) / 2 : 58; y: win.upright ? 52 : 38
                    width: win.upright ? 6 : pill.width - x - 22; height: win.upright ? pill.height - y - 58 : 6
                    Rectangle { anchors.fill: parent; radius: 3; color: BarStyle.track }
                    Rectangle {
                        width: win.upright ? 6 : track.width * pill.shownLevel; height: win.upright ? track.height * pill.shownLevel : 6
                        anchors.bottom: parent.bottom; radius: 3; color: track.lit ? BarStyle.accent : BarStyle.text
                    }
                    Rectangle {
                        visible: track.lit; width: 14; height: 14; radius: 7; color: BarStyle.text
                        x: win.upright ? -4 : track.width * pill.shownLevel - 7; y: win.upright ? track.height * (1 - pill.shownLevel) - 7 : -4
                    }
                }

                // the sign: a speaker, a sun whose rays grow, or a switch that turns over
                Item {
                    id: sign
                    width: 44; height: 44
                    x: 8; y: win.upright ? pill.height - 52 : 8
                    BarIcon { anchors.centerIn: parent; name: root.speaker; size: 24; fill: 1; visible: root.kind === "volume" && !cover.visible }
                    ClippingRectangle {
                        id: cover
                        readonly property bool dim: root.muted || track.lit && grip.onSign
                        visible: root.track !== null && art.status === Image.Ready
                        anchors { fill: parent; margins: 2 } radius: BarStyle.radiusSmall; color: "transparent"
                        Image { id: art; anchors.fill: parent; source: String(root.track?.artUrl ?? ""); sourceSize: Qt.size(88, 88); fillMode: Image.PreserveAspectCrop; asynchronous: true; retainWhileLoading: true }
                        // muted, or the pointer is on it: what a press does
                        Rectangle { anchors.fill: parent; color: "#000000"; opacity: cover.dim ? 0.55 : 0; Behavior on opacity { NumberAnimation { duration: BarStyle.ms(110) } } }
                        BarIcon { visible: cover.dim; anchors.centerIn: parent; name: root.speaker; size: 24; fill: 1; color: "#ffffff" }
                    }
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
                        color: "transparent"
                        transform: Rotation { origin.x: 22; origin.y: 22; axis { x: 0; y: 1; z: 0 } angle: coin.angle }
                        BarIcon { anchors.centerIn: parent; name: root.kind === "mic" ? (coin.lit ? "mic" : "mic_off") : "keyboard_capslock"; size: 26; fill: 1; color: coin.lit ? BarStyle.accent : BarStyle.subtext }
                        SequentialAnimation {
                            id: turn
                            NumberAnimation { target: coin; property: "angle"; from: 0; to: 90; duration: BarStyle.ms(130); easing.type: Easing.InQuad }
                            ScriptAction { script: { coin.lit = root.value > 0.5; coin.angle = -90 } }
                            NumberAnimation { target: coin; property: "angle"; to: 0; duration: BarStyle.ms(260); easing.type: BarStyle.settle; easing.overshoot: 2 }
                        }
                    }
                }

                // lying: which speaker, and the number at the end. Upright: only the number, on top.
                BarText { visible: pill.level && !win.upright; x: 58; y: 10; width: pill.width - x - 78; elide: Text.ElideRight; text: root.track?.title ?? root.detail; font.weight: Font.Medium }
                Item {
                    visible: pill.level
                    readonly property bool number: /^\d+%$/.test(root.text)
                    width: number ? digits.implicitWidth : word.implicitWidth; height: 24
                    x: win.upright ? (pill.width - width) / 2 : pill.width - width - 22; y: win.upright ? 16 : 8
                    RollingNumber { id: digits; visible: parent.number; counting: root.gliding; anchors.verticalCenter: parent.verticalCenter; value: parseInt(root.text) || 0; pixelSize: BarStyle.px(win.upright ? 16 : 18); weight: Font.Bold }
                    BarText { id: word; visible: !parent.number; anchors.verticalCenter: parent.verticalCenter; text: root.text; font.pixelSize: BarStyle.px(win.upright ? 11 : 15); font.weight: Font.Bold }
                }
                BarText { id: words; visible: !pill.level && !win.upright; x: 56; anchors.verticalCenter: parent.verticalCenter; text: pill.level ? "" : root.text; font.pixelSize: BarStyle.px(15); font.weight: Font.DemiBold }

                MouseArea {
                    id: grip
                    anchors.fill: parent; hoverEnabled: true; preventStealing: true; cursorShape: Qt.PointingHandCursor
                    property real from: 0
                    property real at: 0
                    property bool dragged: false
                    readonly property bool onSign: win.upright ? mouseY > pill.height - 56 : mouseX < 56
                    onPressed: m => { from = win.upright ? m.y : m.x; at = root.value; dragged = false; hide.stop() }
                    onPositionChanged: m => {
                        if (!pressed) { hide.restart(); return }       // moving over it keeps it, resting there does not
                        if (!pill.level) return
                        const by = win.upright ? from - m.y : m.x - from
                        if (Math.abs(by) > 4) dragged = true
                        if (dragged) root.put(at + by / (win.upright ? track.height : track.width))
                    }
                    // a press beside the sign goes there, on the sign it mutes
                    onReleased: m => {
                        if (!dragged) { if (!pill.level || onSign) root.flip(); else root.put(win.upright ? 1 - (m.y - track.y) / track.height : (m.x - track.x) / track.width) }
                        hide.restart()
                    }
                    onWheel: w => root.put(root.value + (w.angleDelta.y > 0 ? 0.02 : -0.02))
                }
            }
        }
    }
}
