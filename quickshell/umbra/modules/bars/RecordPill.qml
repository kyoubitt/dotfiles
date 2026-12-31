import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.modules.common
import qs.services

// The buttons of a running recording: pull them to any edge, upright on the sides, folded they are the dot and the time. They start beside a recorded area, so they are not in the video. When the
// whole screen is recorded there is no such place: they start folded. Off unless wanted (Settings > Screen capture): the bar has
// pause and stop.
Scope {
    id: root
    readonly property var want: BarTools.recordWant
    readonly property bool whole: want.mode === "screen"
    // an area with no room beside it
    readonly property bool nearly: { const s = Quickshell.screens.find(s => s.name === want.output); return !!s && !!want.box && want.box.height > s.height - 180 && want.box.width > s.width - 180 }
    property bool folded: false
    property bool moved: false                  // pulled somewhere during this recording
    readonly property bool shown: BarTools.recording && (BarTools.shots.pill ?? false)
    onShownChanged: if (shown) { folded = whole || nearly; moved = false }

    LazyLoader {
        active: root.shown
        PanelWindow {
            id: win
            readonly property var box: root.want.mode === "area" ? root.want.box : null
            readonly property string edge: Config.options?.bars?.shots?.pillEdge ?? "top"
            readonly property real along: Config.options?.bars?.shots?.pillAt ?? 0.27
            readonly property int gap: 12
            // beside the area: under it, over it, right or left of it, whatever has room; it does not count once pulled away
            readonly property var free: {
                const b = win.box, w = pill.width, h = pill.height, g = 26, top = BarStyle.underBar
                if (!b || root.moved) return null
                const cx = Math.max(gap, Math.min(width - w - gap, b.x + (b.width - w) / 2)), cy = Math.max(top, Math.min(height - h - gap, b.y + (b.height - h) / 2))
                if (b.y + b.height + g + h + gap <= height) return Qt.point(cx, b.y + b.height + g)
                if (b.y - g - h >= top) return Qt.point(cx, b.y - g - h)
                if (b.x + b.width + g + w + gap <= width) return Qt.point(b.x + b.width + g, cy)
                if (b.x - g - w >= gap) return Qt.point(b.x - g - w, cy)
                return null
            }
            readonly property bool upright: !free && (edge === "left" || edge === "right")
            readonly property point home: free ? free : Qt.point(
                edge === "left" ? gap : edge === "right" ? width - pill.width - gap : gap + along * (width - pill.width - 2 * gap),
                edge === "top" ? BarStyle.underBar : edge === "bottom" ? height - pill.height - gap : BarStyle.underBar + along * (height - pill.height - gap - BarStyle.underBar))
            screen: Quickshell.screens.find(s => s.name === root.want.output) ?? Quickshell.screens[0]
            color: "transparent"; exclusionMode: ExclusionMode.Ignore
            anchors { left: true; right: true; top: true; bottom: true }
            WlrLayershell.layer: WlrLayer.Overlay; WlrLayershell.namespace: "quickshell:umbra-record-pill"
            mask: Region { item: pill }
            SoftWallpaper { id: wall; screen: Qt.size(win.width, win.height); on: BarStyle.blur }

            GlassPane {
                id: pill
                backdrop: wall.ready ? wall : null; bend: 0
                property bool ready: false
                property point from
                width: row.width + 12; height: row.height + 12; radius: Math.min(width, height) / 2
                x: Math.round(pull.active ? from.x + pull.activeTranslation.x : win.home.x)
                y: Math.round(pull.active ? from.y + pull.activeTranslation.y : win.home.y)
                color: Qt.alpha(BarStyle.surface, Math.max(0.8, BarStyle.glassTint))
                opacity: ready ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: BarStyle.motionNormal } }
                Behavior on x { enabled: pill.ready && !pull.active; NumberAnimation { duration: BarStyle.motionSlow; easing.type: BarStyle.settle; easing.overshoot: BarStyle.give } }
                Behavior on y { enabled: pill.ready && !pull.active; NumberAnimation { duration: BarStyle.motionSlow; easing.type: BarStyle.settle; easing.overshoot: BarStyle.give } }
                Timer { running: win.width > 0 && pill.width > 20; interval: 40; onTriggered: pill.ready = true }
                HoverHandler { cursorShape: pull.active ? Qt.ClosedHandCursor : Qt.OpenHandCursor }
                DragHandler {
                    id: pull
                    target: null; grabPermissions: PointerHandler.CanTakeOverFromAnything
                    onActiveChanged: {
                        if (active) { pill.from = Qt.point(pill.x, pill.y); return }
                        // where its middle was let go, as parts of the screen, kept a little out of the corners
                        const u = (pill.from.x + persistentTranslation.x + pill.width / 2) / win.width, v = (pill.from.y + persistentTranslation.y + pill.height / 2) / win.height
                        persistentTranslation = Qt.vector2d(0, 0)
                        const wide = Math.abs(u - 0.5) * win.width, tall = Math.abs(v - 0.5) * win.height
                        // the screen's two diagonals at 45 degrees from its corners decide: past them it belongs to a side
                        const side = win.width / 2 - wide < win.height / 2 - tall, at = ((side ? v : u) - 0.08) / 0.84
                        Config.setNestedValue("bars.shots.pillEdge", side ? (u < 0.5 ? "left" : "right") : v < 0.5 ? "top" : "bottom")
                        Config.setNestedValue("bars.shots.pillAt", Number(Math.max(0, Math.min(1, at)).toFixed(3)))
                        root.moved = true
                    }
                }

                Grid {
                    id: row
                    x: 6; y: 6; spacing: 2
                    columns: win.upright ? 1 : 9
                    horizontalItemAlignment: Grid.AlignHCenter; verticalItemAlignment: Grid.AlignVCenter
                    // the dot and the time: pressed while folded, the rest comes back
                    Item {
                        width: win.upright ? 40 : time.width + 34; height: win.upright ? 46 : 36
                        Rectangle {
                            id: dot
                            readonly property bool held: BarTools.recordPhase === "paused"
                            x: win.upright ? 15 : 11; y: win.upright ? 7 : 13; width: 10; height: 10; radius: 5
                            color: held ? BarStyle.faint : BarStyle.danger
                            // one breath a second, and none in a video of the whole screen
                            opacity: held || root.whole || BarTools.recordSeconds % 2 === 0 ? 1 : 0.45
                            Behavior on opacity { NumberAnimation { duration: BarStyle.ms(300) } }
                        }
                        BarText {
                            id: time
                            x: win.upright ? Math.round((parent.width - width) / 2) : 27; y: win.upright ? 20 : Math.round((parent.height - height) / 2)
                            text: BarTools.recordPhase === "saving" ? "Saving" : BarTools.clock(BarTools.recordSeconds)
                            font.weight: Font.DemiBold; font.pixelSize: BarStyle.px(win.upright ? 12 : 14); font.features: ({ tnum: 1 }); font.hintingPreference: Font.PreferDefaultHinting
                        }
                        TapHandler { onTapped: root.folded = !root.folded }
                    }
                    component Key: PanelButton { visible: !root.folded && BarTools.recordPhase !== "saving"; tone: "plain"; size: 36; iconSize: 20; radius: 18 }
                    Key { icon: BarTools.recordPhase === "paused" ? "play_arrow" : "pause"; tip: BarTools.recordPhase === "paused" ? "Go on" : "Pause"; onTapped: BarTools.pauseRecording() }
                    Key { icon: "stop"; solid: true; tone: "filled"; accentColor: BarStyle.danger; inkOnAccentColor: BarStyle.surface; tip: "Stop and save"; onTapped: BarTools.stopRecording() }
                    // press to mute, scroll for how loud
                    component Voice: Key {
                        id: v
                        property string what
                        property string name
                        property var icons
                        readonly property bool off: !!BarTools.recordMuted[what] || BarTools.recordLevel(what) === 0
                        icon: turned.running ? "" : icons[off ? 1 : 0]; opacity: off ? 0.55 : 1
                        tip: turned.running ? "" : (off ? name + " is muted" : name + " " + Math.round(BarTools.recordLevel(what) * 100) + " %") + ". Scroll to change"
                        onTapped: BarTools.muteRecording(what)
                        BarText { anchors.centerIn: parent; visible: turned.running; text: Math.round(BarTools.recordLevel(v.what) * 100); font.pixelSize: BarStyle.px(12); font.weight: Font.Bold }
                        Timer { id: turned; interval: 900 }
                        WheelHandler {
                            property real sum: 0
                            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                            onWheel: e => { sum += e.angleDelta.y; const n = Math.trunc(sum / 60); if (n !== 0) { sum -= n * 60; BarTools.turnRecording(v.what, n * 0.05); turned.restart() } }
                        }
                    }
                    Voice { visible: !root.folded && !!root.want.computer && BarTools.recordPhase !== "saving"; what: "computer"; name: "Sound"; icons: ["volume_up", "volume_off"] }
                    Voice { visible: !root.folded && !!root.want.mic && BarTools.recordPhase !== "saving"; what: "mic"; name: "Microphone"; icons: ["mic", "mic_off"] }
                    Key { icon: win.upright ? "keyboard_arrow_up" : "chevron_left"; tip: "Fold"; onTapped: root.folded = true }
                }
            }
        }
    }
}
