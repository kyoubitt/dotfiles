import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs
import qs.services
import qs.modules.common
import "ilya" as Ilya

// The capture panel (Alt+Z): start a recording, keep the last moments, how loud each sound is, the computer and the latest clips.
// The same sheet of glass as the quick panel, out of the same edge. BarTools does the work.
Scope {
    id: root
    readonly property bool open: BarState.capture && !NiriService.inOverview && !GlobalStates.screenLocked
    readonly property string phase: BarTools.recordPhase
    readonly property bool busy: phase !== "idle"
    property string note: ""
    readonly property var stats: [
        { i: "memory", t: "Processor", l: ResourceUsage.cpuUsage }, { i: "developer_board", t: "Graphics", l: ResourceUsage.gpuUsage },
        { i: "memory_alt", t: "Memory", l: ResourceUsage.memoryUsedPercentage }, { i: "thermostat", t: "Heat", l: ResourceUsage.tempPercentage, v: Math.round(ResourceUsage.cpuTemp) + "°" }]

    function say(what: string): void { note = what; quiet.restart() }
    Timer { id: quiet; interval: 2500; onTriggered: root.note = "" }
    function shut(): void { BarState.capture = false }
    // the panel is out of the picture first: closed, and two pictures of the screen later
    function leave(go: var): void { shut(); later.go = go; if (win.progress === 0) later.restart() }
    Timer { id: later; property var go: null; interval: 50; onTriggered: { const g = go; go = null; if (g) g() } }
    readonly property string mode: ["window", "area"].includes(BarTools.shots.recordMode) ? BarTools.shots.recordMode : "screen"
    function record(): void { if (mode === "screen") leave(() => BarTools.toggleRecording()); else tool(mode === "window" ? "videoWindow" : "video") }
    function tool(word: string): void { leave(() => BarTools.shotTool(word, "")) }

    // which sounds are in the video, and how loud. While it records a sound can only be muted, not added
    function has(key: string): bool { return busy ? !!BarTools.recordWant[key] && !BarTools.recordMuted[key] : key === "mic" ? BarTools.shots.mic ?? false : BarTools.shots.sound ?? true }
    function flip(key: string): void {
        if (!busy) Config.setNestedValue(key === "mic" ? "bars.shots.mic" : "bars.shots.sound", !has(key))
        else if (BarTools.recordWant[key]) BarTools.muteRecording(key)
        else say("Not in this recording")
    }
    function loud(key: string, v: real): void { if (!busy && !has(key)) flip(key); BarTools.turnRecording(key, v - BarTools.recordLevel(key)) }

    // closed on its own (lock, overview): it does not come back by itself
    onOpenChanged: {
        if (!open) BarState.capture = false
        move.stop(); move.to = open ? 1 : 0; move.duration = open ? BarStyle.motionNormal : BarStyle.motionFast; move.easing.type = open ? Easing.OutExpo : Easing.InCubic
        move.start()
        if (open) { ResourceUsage.keepAlive(); clips.refresh(); clips.home() } else ResourceUsage.releaseKeepAlive()
    }
    Component.onDestruction: if (open) ResourceUsage.releaseKeepAlive()
    Connections { target: BarTools; function onRecorded(file, ok, why) { if (root.open) clips.refresh() } }

    function press(word: string): void {
        if (GlobalStates.screenLocked) return
        if (word === "save") BarTools.saveReplay()
        else if (word === "toggle") { if (!BarState.capture) { GlobalStates.searchOpen = false; BarState.closeOverlays() } BarState.capture = !BarState.capture }
    }
    KeyListener { name: "capture"; onPressed: word => root.press(word) }
    IpcHandler {
        target: "capture"
        function toggle(): void { root.press("toggle") }
        function save(): void { root.press("save") }
        function replay(): void { BarTools.toggleReplay() }
        // what the buttons do: record (what is chosen), videoWindow, video (an area) or region (a picture)
        function pick(word: string): void { if (word === "record") { if (!root.busy) root.record() } else if (["videoWindow", "video", "region"].includes(word)) root.tool(word) }
        function status(): string { return JSON.stringify({ open: root.open, recording: root.phase, replay: BarTools.replay, held: BarTools.replayHeld, why: BarTools.replayWhy }) }
    }

    PanelWindow {
        id: win
        property real progress: 0
        NumberAnimation { id: move; target: win; property: "progress"; onStopped: if (win.progress === 0 && later.go) later.restart() }
        // A window takes a tenth of a second to make, so this one is always there: empty and untouchable, under everything, where
        // it costs a game nothing. Opening only lifts it to the top.
        readonly property bool up: root.open || progress > 0.001
        visible: true
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        anchors { left: true; right: true; top: true; bottom: true }
        WlrLayershell.namespace: "quickshell:umbra-capture"
        WlrLayershell.layer: up ? WlrLayer.Overlay : WlrLayer.Background
        WlrLayershell.keyboardFocus: root.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        mask: Region { item: root.open ? back : win.up ? panel : nowhere }
        Item { id: nowhere }
        MouseArea { id: back; y: BarStyle.barHeight; width: parent.width; height: parent.height - y; onClicked: root.shut() }
        Item { focus: true; Keys.onEscapePressed: root.shut(); Keys.onLeftPressed: clips.step(-1); Keys.onRightPressed: clips.step(1); Keys.onReturnPressed: if (!root.busy) root.record(); Keys.onEnterPressed: if (!root.busy) root.record() }

        SoftWallpaper { id: paper; screen: Qt.size(win.width, win.height); on: BarStyle.blur }
        GlassSheet { id: glass; wall: paper; visible: panel.visible; edge: "left"; x: panel.x; y: panel.y; width: panel.width; height: panel.height }
        BackgroundEffect.blurRegion: SheetBlur { sheet: glass }

        Item {
            id: panel
            readonly property real first: BarStyle.barHeight + 2 * BarStyle.flare + 4
            readonly property real room: win.height - BarStyle.flare - 6 - first
            visible: win.up && win.progress > 0.001
            clip: true
            width: Math.round(384 * win.progress)
            height: Math.round(Math.min(room, 84 + col.implicitHeight + 28))
            y: Math.round(Math.max(first, Math.min(first + room - height, (win.height - height) / 2)))
            Behavior on height { enabled: win.progress > 0.9; NumberAnimation { duration: BarStyle.motionNormal; easing.type: Easing.OutCubic } }
            MouseArea { anchors.fill: parent }

            Item {
                width: 384; height: parent.height
                opacity: Math.max(0, Math.min(1, (win.progress - 0.3) / 0.7))
                scale: 0.97 + 0.03 * win.progress
                transformOrigin: Item.Left

                PanelTitle {
                    x: 20; y: 20; width: parent.width - 40
                    title: "Capture"
                    sub: root.note || (({ idle: "Ready", counting: "Starting", starting: "Starting", paused: "Paused", saving: "Saving" })[root.phase] ?? "Recording")
                    PanelButton { tone: "plain"; radius: 19; size: 38; iconSize: 20; icon: "settings"; tip: "Settings"; onTapped: { root.shut(); BarState.settingsPage("Screen capture") } }
                    PanelButton { tone: "plain"; radius: 19; size: 38; iconSize: 20; icon: "close"; tip: "Close"; onTapped: root.shut() }
                }
                Flickable {
                    id: flick
                    anchors { fill: parent; topMargin: 84; bottomMargin: 10 }
                    contentHeight: col.implicitHeight + 6
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    Column {
                        id: col
                        x: 20; width: parent.width - 40
                        spacing: 28

                        // what to record, and the one button that does it
                        Column {
                            visible: !root.busy
                            width: parent.width; spacing: 14
                            Segments {
                                items: [{ v: "screen", t: "Screen", i: "desktop_windows" }, { v: "window", t: "Window", i: "select_window" }, { v: "area", t: "Area", i: "screenshot_region" }]
                                value: root.mode; onPicked: v => Config.setNestedValue("bars.shots.recordMode", v)
                            }
                            Row {
                                width: parent.width; spacing: 8
                                BarButton {
                                    width: parent.width - 68; height: 60; radius: 30; tone: "filled"
                                    onTapped: root.record()
                                    Row {
                                        anchors.centerIn: parent; spacing: 9
                                        BarIcon { anchors.verticalCenter: parent.verticalCenter; name: "fiber_manual_record"; size: 20; fill: 1; color: BarStyle.inkOnAccent }
                                        BarText { anchors.verticalCenter: parent.verticalCenter; text: "Record"; color: BarStyle.inkOnAccent; font.pixelSize: BarStyle.px(16); font.weight: Font.Bold }
                                    }
                                }
                                PanelButton { size: 60; radius: 30; iconSize: 25; icon: "photo_camera"; tip: "Screenshot"; onTapped: root.tool("region") }
                            }
                        }
                        Item {
                            visible: root.busy
                            width: parent.width; height: 64
                            Rectangle {
                                x: 4; anchors.verticalCenter: time.verticalCenter; width: 12; height: 12; radius: 6
                                color: root.phase === "paused" ? BarStyle.faint : BarStyle.danger
                                opacity: root.phase === "paused" || BarTools.recordSeconds % 2 === 0 ? 1 : 0.45
                                Behavior on opacity { NumberAnimation { duration: BarStyle.ms(300) } }
                            }
                            BarText { id: time; x: 28; text: BarTools.clock(BarTools.recordSeconds); font.pixelSize: BarStyle.px(34); font.weight: Font.Bold; font.features: ({ tnum: 1 }) }
                            BarText { x: 28; anchors.bottom: parent.bottom; text: ({ window: "One window", area: "An area" })[BarTools.recordWant.mode] ?? "The whole screen"; font.pixelSize: BarStyle.px(13); color: BarStyle.subtext }
                            Row {
                                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                                spacing: 8
                                PanelButton { size: 52; radius: 26; iconSize: 24; solid: true; icon: root.phase === "paused" ? "play_arrow" : "pause"; tip: root.phase === "paused" ? "Go on" : "Pause"; onTapped: BarTools.pauseRecording() }
                                PanelButton { size: 52; radius: 26; iconSize: 26; solid: true; tone: "filled"; accentColor: BarStyle.danger; inkOnAccentColor: BarStyle.surface; icon: "stop"; tip: "Stop and save"; onTapped: { BarTools.stopRecording(); root.shut() } }
                            }
                        }

                        Column {
                            width: parent.width; spacing: 8
                            WideToggle {
                                icon: "replay"; title: "Instant Replay"; on: BarTools.replay; arrow: false
                                sub: BarTools.replayWhy !== "" ? BarTools.replayWhy : !on ? "Off" : BarTools.replaySaving ? "Saving" : BarTools.replayHeld < 1 ? "Starting" : "Last " + BarTools.clock(BarTools.replayHeld) + " ready"
                                onTapped: BarTools.toggleReplay()
                                BarSwitch { anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter } checked: BarTools.replay; onToggled: BarTools.toggleReplay() }
                            }
                            Segments {
                                visible: BarTools.replay
                                items: [{ v: 30, t: "30 s" }, { v: 60, t: "1 min" }, { v: 120, t: "2 min" }, { v: 300, t: "5 min" }]
                                value: BarTools.replayLength
                                onPicked: v => Config.setNestedValue("bars.shots.replayLength", v)
                            }
                            BarButton {
                                visible: BarTools.replay
                                width: parent.width; height: 44; radius: 22; tone: "tonal"
                                opacity: BarTools.replayHeld > 0 ? 1 : 0.5
                                onTapped: if (BarTools.replayHeld > 0) BarTools.saveReplay()
                                BarText { anchors.centerIn: parent; text: "Save replay"; font.pixelSize: BarStyle.px(15); font.weight: Font.Bold }
                                BarText { anchors { right: parent.right; rightMargin: 18; verticalCenter: parent.verticalCenter } text: "Alt F10"; color: BarStyle.subtext; font.pixelSize: BarStyle.px(12) }
                            }
                        }

                        // how it is recorded
                        Column {
                            width: parent.width; spacing: 12
                            Row {
                                RoundToggle { icon: Notifications.silent ? "notifications_off" : "notifications"; title: Notifications.silent ? "Muted" : "Messages"; on: Notifications.silent; onTapped: Notifications.toggleSilent() }
                                RoundToggle { enabled: !root.busy; opacity: enabled ? 1 : 0.4; icon: "arrow_selector_tool"; title: "Pointer"; on: BarTools.shots.pointer ?? true; onTapped: Config.setNestedValue("bars.shots.pointer", !on) }
                                RoundToggle { enabled: !root.busy; opacity: enabled ? 1 : 0.4; icon: "timer_3_alt_1"; title: "Countdown"; on: BarTools.shots.countdown ?? true; onTapped: Config.setNestedValue("bars.shots.countdown", !on) }
                                RoundToggle { icon: "sports_esports"; title: "Game mode"; on: GameMode.active; onTapped: GameMode.toggle() }
                            }
                            Row {
                                visible: !root.busy
                                spacing: 8
                                Repeater {
                                    model: [{ k: "quality", i: "high_quality", t: "Quality", d: "good", o: [["small", "Small"], ["good", "Good"], ["very", "Very good"], ["best", "Best"]] },
                                        { k: "fps", i: "speed", t: "Frames", d: 30, o: [24, 30, 60, 120].filter(n => n <= 30 || n <= BarTools.fastest + 1).map(n => [n, n + " fps"]) }]
                                    // a tap takes the next one, a right click the one before
                                    delegate: BarButton {
                                        id: pickOne
                                        required property var modelData
                                        readonly property int at: Math.max(0, modelData.o.findIndex(o => o[0] === (BarTools.shots[modelData.k] ?? modelData.d)))
                                        function turn(by: int): void { const o = modelData.o; Config.setNestedValue("bars.shots." + modelData.k, o[(at + by + o.length) % o.length][0]) }
                                        width: (col.width - 8) / 2; height: 54; radius: 27; tone: "tonal"
                                        onTapped: turn(1); onSecondary: turn(-1)
                                        BarIcon { x: 16; anchors.verticalCenter: parent.verticalCenter; name: pickOne.modelData.i; size: 22; color: BarStyle.subtext }
                                        Column {
                                            x: 48; anchors.verticalCenter: parent.verticalCenter
                                            BarText { text: pickOne.modelData.t; font.pixelSize: BarStyle.px(12); color: BarStyle.subtext }
                                            BarText { text: pickOne.modelData.o[pickOne.at][1]; font.pixelSize: BarStyle.px(14); font.weight: Font.Bold }
                                        }
                                    }
                                }
                            }
                        }

                        Column {
                            width: parent.width; spacing: 12
                            Level {
                                label: "Computer"; value: BarTools.recordLevel("computer"); off: !root.has("computer"); icon: off ? "volume_off" : "volume_up"
                                onMoved: v => root.loud("computer", v)
                                onIconTapped: root.flip("computer")
                            }
                            Level {
                                label: "Microphone"; value: BarTools.recordLevel("mic"); off: !root.has("mic"); icon: off ? "mic_off" : "mic"
                                onMoved: v => root.loud("mic", v)
                                onIconTapped: root.flip("mic")
                            }
                        }

                        Column {
                            visible: clips.files.length > 0
                            width: parent.width; spacing: 8
                            Item {
                                width: parent.width; height: 28
                                PanelLabel { topPadding: 0; anchors.verticalCenter: parent.verticalCenter; text: "Recent clips" }
                                BarButton {
                                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                                    width: all.width + 20; height: 28; radius: 14; tone: "plain"
                                    onTapped: { root.shut(); Quickshell.execDetached(["xdg-open", BarTools.recordDir]) }
                                    BarText { id: all; anchors.centerIn: parent; text: "Show all"; font.pixelSize: BarStyle.px(13); color: BarStyle.subtext }
                                }
                            }
                            ClipStrip { id: clips; width: parent.width; tall: 128; onSaid: what => root.say(what); onAway: root.shut() }
                        }

                        // the computer, in one quiet line
                        Row {
                            id: line
                            width: parent.width
                            Repeater {
                                model: 4
                                delegate: Item {
                                    id: cell
                                    required property int index
                                    readonly property var s: root.stats[index]
                                    width: line.width / 4; height: 24
                                    Row {
                                        anchors.centerIn: parent; spacing: 6
                                        BarIcon { anchors.verticalCenter: parent.verticalCenter; name: cell.s.i; size: 17; color: cell.s.l >= 0.9 ? BarStyle.danger : BarStyle.subtext }
                                        BarText { anchors.verticalCenter: parent.verticalCenter; text: cell.s.v ?? Math.round(cell.s.l * 100) + "%"; font.pixelSize: BarStyle.px(13); font.weight: Font.DemiBold; font.features: ({ tnum: 1 }) }
                                    }
                                    HoverHandler { id: over }
                                    BarTip { text: cell.s.t; external: over.hovered }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
