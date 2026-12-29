pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets
import qs
import qs.services
import qs.modules.common

// A small pill for the things that matter: volume, brightness, mic mute and Caps Lock. It appears on the screen you are working on, never takes the pointer, and updates in
// place while a key is held. `ipc call osd display <kind> [percent]` shows one for testing.
Scope {
    id: root

    readonly property var options: Config.options?.bars?.osd ?? ({})
    readonly property bool enabled: options.enable ?? true
    readonly property string position: options.position ?? "bottom"
    readonly property int timeout: options.timeout ?? 1500

    // What the pill shows right now.
    property string icon: ""
    property string label: ""
    property real value: -1          // 0..1 draws a bar; -1 = text only
    property string text: ""
    property bool shown: false
    property real lift: 0            // the dock is in use: the pill stands on top of it
    Binding { target: BarState; property: "pillLow"; value: root.shown && root.position !== "top" && root.lift === 0 }
    Binding { target: BarState; property: "pillRaised"; value: root.shown && root.lift > 0 }
    property bool warm: false        // quiet for the first moments, while services report their state

    // Nothing is shown while the user is already looking at a slider or the screen is covered.
    readonly property bool quiet: BarState.sidebar !== "" || GlobalStates.barPopup !== null || NiriService.inOverview || GlobalStates.screenLocked

    Timer { interval: 3000; running: true; onTriggered: root.warm = true }
    Timer { id: hide; interval: root.timeout; onTriggered: root.shown = false }

    function show(icon: string, label: string, value: real, text: string): void {
        if (!root.enabled || !root.warm || root.quiet) return
        root.icon = icon; root.label = label; root.value = value; root.text = text
        if (!root.shown) root.lift = root.position === "top" ? 0 : BarState.dockHeld
        root.shown = true
        hide.restart()
    }

    function showVolume(): void {
        const a = Audio.sink?.audio
        if (!a) return
        const v = a.volume ?? 0
        root.show(a.muted || v <= 0 ? "volume_off" : (v < 0.5 ? "volume_down" : "volume_up"), "Volume", a.muted ? 0 : Math.min(1, v), a.muted ? "Muted" : Math.round(v * 100) + "%")
    }
    function showBrightness(): void {
        const m = Brightness.monitors[0]
        if (!m) return
        root.show("brightness_6", "Brightness", m.brightness, Math.round(m.brightness * 100) + "%")
    }
    function showMic(): void {
        const muted = Audio.source?.audio?.muted ?? false
        root.show(muted ? "mic_off" : "mic", "Microphone", -1, muted ? "Microphone muted" : "Microphone on")
    }

    Connections { target: Audio.sink?.audio ?? null; function onVolumeChanged(): void { root.showVolume() } function onMutedChanged(): void { root.showVolume() } }
    Connections { target: Audio.source?.audio ?? null; function onMutedChanged(): void { root.showMic() } }
    Connections { target: Brightness; function onBrightnessChanged(): void { root.showBrightness() } }
    // Caps and num lock have no event; the keyboard LEDs are read a few times a second by one shell loop.
    property string locks: ""
    Process {
        running: root.enabled
        command: ["sh", "-c", "while :; do c=$(cat /sys/class/leds/*::capslock/brightness 2>/dev/null | sort -rn | head -1); n=$(cat /sys/class/leds/*::numlock/brightness 2>/dev/null | sort -rn | head -1); echo \"${c:-0}${n:-0}\"; sleep 0.3; done"]
        stdout: SplitParser {
            onRead: line => {
                const now = line.trim()
                const was = root.locks
                root.locks = now
                if (was !== now) BarState.capsOn = now.length > 1 && now[0] !== "0"
                if (was === "" || was === now || now.length < 2) return
                if (was[0] !== now[0]) root.show("keyboard_capslock", "Caps Lock", -1, now[0] !== "0" ? "Caps Lock on" : "Caps Lock off")
            }
        }
    }

    IpcHandler {
        target: "osd"
        function display(kind: string, percent: string): void {
            const p = Math.max(0, Math.min(100, parseInt(percent))) / 100
            const wasWarm = root.warm
            root.warm = true
            if (kind === "volume") root.show("volume_up", "Volume", isNaN(p) ? 0.5 : p, (isNaN(p) ? 50 : Math.round(p * 100)) + "%")
            else if (kind === "brightness") root.show("brightness_6", "Brightness", isNaN(p) ? 0.5 : p, (isNaN(p) ? 50 : Math.round(p * 100)) + "%")
            else if (kind === "mic") root.show("mic_off", "Microphone", -1, "Microphone muted")
            else if (kind === "caps") { BarState.capsOn = percent !== "0"; root.show("keyboard_capslock", "Caps Lock", -1, percent !== "0" ? "Caps Lock on" : "Caps Lock off") }
            else if (kind === "layout") root.show("keyboard", "Layout", -1, "English (US)")
            else if (kind === "media") root.show("play_arrow", "Media", -1, "Playing")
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
            implicitWidth: 380
            implicitHeight: 76 + root.lift
            anchors { top: root.position === "top"; bottom: root.position !== "top" }
            WlrLayershell.namespace: "quickshell:umbra-osd"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            mask: Region {}
            BackgroundEffect.blurRegion: Region {
                SheetBlur { sheet: pill; on: pill.visible && !pill.bare }
                Region { item: BarStyle.blur && pill.visible && pill.bare ? pill : null; radius: Math.min(pill.height / 2, BarStyle.radiusSheet) }
            }

            // rises out of the edge and sinks back into it; the content rides along
            GlassSheet {
                id: pill
                readonly property bool bar: root.value >= 0
                property real out: root.shown ? 1 : 0
                Behavior on out { NumberAnimation { duration: BarStyle.ms(root.shown ? 140 : 120); easing.type: root.shown ? Easing.OutCubic : Easing.InCubic } }
                readonly property bool atTop: root.position === "top"
                edge: atTop ? "top" : "bottom"
                width: bar ? 264 : Math.max(150, line.implicitWidth + 66)
                height: bare ? 50 : 50 * out
                opacity: bare ? out : 1        // off the edge it fades instead of rising
                x: Math.round((parent.width - width) / 2)
                y: atTop ? 0 : parent.height - height - root.lift
                bare: root.lift > 0
                GlassPane { anchors.fill: parent; visible: pill.bare; radius: Math.min(height / 2, BarStyle.radiusSheet) }
                visible: out > 0.01
                Behavior on width { NumberAnimation { duration: BarStyle.ms(100); easing.type: Easing.OutCubic } }

                Item {
                    id: inside
                    width: parent.width; height: 50
                    y: pill.atTop ? pill.height - height : 0

                    // the level is the pill: it fills up behind the icon and the number, which turn dark as it passes them
                    ClippingRectangle {
                        id: track
                        visible: pill.bar
                        anchors { fill: parent; margins: 7 }
                        radius: Math.min(height / 2, Math.max(6, BarStyle.radiusSheet - 7)); color: BarStyle.card
                        property real level: Math.max(0, Math.min(1, root.value))
                        Behavior on level { NumberAnimation { duration: BarStyle.ms(70); easing.type: Easing.OutCubic } }
                        readonly property bool full: root.value >= 0.995
                        component Face: Item {
                            property color ink
                            width: track.width; height: track.height
                            BarIcon { x: 12; anchors.verticalCenter: parent.verticalCenter; name: root.icon; size: 20; fill: 1; color: parent.ink }
                            RollingNumber { visible: /^\d+%$/.test(root.text); anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter } value: parseInt(root.text) || 0; pixelSize: BarStyle.px(14); weight: Font.DemiBold; color: parent.ink }
                            BarText { visible: !/^\d+%$/.test(root.text); anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter } text: root.text; font.pixelSize: BarStyle.px(14); font.weight: Font.DemiBold; color: parent.ink }
                        }
                        Face { ink: BarStyle.text }
                        Item {
                            width: Math.round(track.width * track.level); height: track.height; clip: true
                            Rectangle { anchors.fill: parent; color: BarStyle.accent }
                            Face { ink: BarStyle.onAccent }
                        }
                        // full: one glint along it, so you know there is no more
                        Rectangle {
                            id: glint
                            width: 60; height: track.height; x: -width; visible: x > -width && x < track.width
                            gradient: Gradient { orientation: Gradient.Horizontal; GradientStop { position: 0; color: "#00ffffff" } GradientStop { position: 0.5; color: "#55ffffff" } GradientStop { position: 1; color: "#00ffffff" } }
                            NumberAnimation { id: sweep; target: glint; property: "x"; from: -glint.width; to: track.width; duration: BarStyle.ms(420); easing.type: Easing.InOutQuad }
                        }
                        onFullChanged: if (full && root.shown) sweep.restart()
                    }

                    // Text only.
                    // Caps Lock: a key with an A that lights up
                    Rectangle {
                        id: key
                        readonly property bool caps: root.label === "Caps Lock"
                        visible: !pill.bar && caps
                        x: 14; anchors.verticalCenter: parent.verticalCenter; width: 30; height: 30; radius: 9
                        color: BarState.capsOn ? BarStyle.accent : BarStyle.cardHigh
                        Behavior on color { ColorAnimation { duration: BarStyle.motionFast } }
                        BarText { anchors.centerIn: parent; text: BarState.capsOn ? "A" : "a"; font.pixelSize: 17; font.weight: Font.Bold; color: BarState.capsOn ? BarStyle.onAccent : BarStyle.subtext }
                    }
                    BarIcon { visible: !pill.bar && !key.caps; x: 20; anchors.verticalCenter: parent.verticalCenter; name: root.icon; size: 20; fill: 1 }
                    BarText { id: line; visible: !pill.bar; x: key.caps ? 56 : 48; anchors.verticalCenter: parent.verticalCenter; text: root.text; font.weight: Font.DemiBold }
                }
            }
        }
    }
}
