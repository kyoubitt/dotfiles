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
import qs.modules.bars.ilya as Ilya

// Screenshots as quick as grim and slurp: the screen freezes, you drag a box, and letting go copies and saves it. A click takes
// the window under it, Enter the whole screen. Afterwards the shot waits in the corner for a moment (ShotCard): click it to draw
// on it, drag it into an app, or leave it. Settings > Screen capture > "When I let go" can show the tools first instead: then the
// box stays, with handles, pens, copy and save. Video always works like that, because it has things to choose.
// Space while dragging carries the box along, as in slurp. With the tools: arrows move the box, with Shift they resize it, with
// Ctrl in bigger steps; Space or Enter copy, Ctrl+S save, S select, B I Z R E T M U G pens, Ctrl+Z/Y.
// 1 area, 2 window, 3 screen, V video, A M P its sound, microphone and pointer, Esc leaves.
// `ipc call screenshot region|window|screen|last|edit <png>|take <mode> <action>`.
Scope {
    id: root

    property bool open: false
    property string mode: "region"     // region | window | screen
    property bool words: false         // the text of the next picture is wanted, not the picture
    property bool video: false         // the bar is on Video: what is chosen gets recorded instead
    property string outName: ""
    property bool busy: false
    property bool exporting: false
    // For scripts: `screenshot take <mode> <action>` goes straight through without the tools.
    property string pending: ""
    property var pendingRect: null

    // The region (in the screen's own pixels as drawn) and the chosen window.
    property rect sel: Qt.rect(0, 0, 0, 0)    // one value, so a pointer move updates everything once
    readonly property real selX: sel.x
    readonly property real selY: sel.y
    readonly property real selW: sel.width
    readonly property real selH: sel.height
    property int windowId: -1
    property var scene: null           // the frozen screen with its marks, set by the visible overlay

    readonly property string runtime: Quickshell.env("XDG_RUNTIME_DIR") || "/tmp"
    readonly property string shotsDir: BarTools.shotsDir
    // letting go of the mouse: done (copy and save) | copy | tools
    readonly property string release: root.shots.release ?? "done"
    readonly property bool quick: root.release !== "tools"
    readonly property string letGo: words ? "copy" : root.release === "copy" ? "copy" : "save"
    // what Space and Enter do with the tools open
    readonly property string usual: Config.options?.bars?.shots?.action === "save" ? "save" : "copy"
    property int seq: 0
    readonly property string frozen: runtime + "/umbra-shot-frozen-" + seq + ".ppm"
    readonly property bool hasRegion: root.selW > 8 && root.selH > 8
    // A region with nothing dragged is the whole screen.
    readonly property bool ready: root.mode === "window" ? root.windowId >= 0 : true
    readonly property var screenObj: Quickshell.screens.find(s => s.name === root.outName) ?? Quickshell.screens[0]

    function begin(mode: string, video = false): void {
        if (root.open || root.busy) { if (root.open) { root.video = video; root.setMode(mode) } return }
        if (video && BarTools.recordPhase !== "idle") return
        if (GlobalStates.screenLocked) return
        BarState.closeAll()
        // The launcher holds the keyboard exclusively; with it open the overlay never sees Space.
        GlobalStates.searchOpen = false            // the Waffle app menu holds the keyboard too
        GlobalStates.sessionOpen = false
        corner.hide()
        BarState.closeOverlays()                  // wallpaper picker, switcher: anything else that holds the keyboard
        if (!root.pendingRect) root.sel = Qt.rect(0, 0, 0, 0)
        root.mode = mode; root.video = video; root.words = false
        if (mode === "window") root.lookAtWindows()
        root.outName = NiriService.currentOutput || Quickshell.screens[0].name
        // the window in use; with none in focus, the one last used on this workspace, or simply the first
        const all = NiriService.windows ?? []
        const ws = (NiriService.allWorkspaces ?? []).find(w => w.is_focused)
        root.windowId = (NiriService.activeWindow ?? all.find(w => w.is_focused) ?? all.find(w => w.id === ws?.active_window_id) ?? all.find(w => w.workspace_id === ws?.id) ?? all[0])?.id ?? -1
        root.seq++
        root.busy = true
        // "Screenshot copied" from the last one must not be in this one: send it away, and wait until it has gone.
        const old = Notifications.popupList.filter(n => n.appName === "Screenshot")
        old.forEach(n => Notifications.timeoutNotification(n.notificationId))
        const wait = old.length > 0 || corner.alive ? 0.4 : 0
        grab.command = ["sh", "-c", (wait > 0 ? "sleep " + wait + "; " : "") + "grim " + (root.shots.shotPointer ? "-c " : "") + "-t ppm -o " + root.outName + " \"" + root.frozen + "\""]
        grab.running = true
    }
    // a colour off the screen: hyprpicker copies it. The overlay has to be gone first
    function pickColour(): void { root.cancel(); dropper.restart() }
    Timer { id: dropper; interval: 200; onTriggered: Quickshell.execDetached(["hyprpicker", "-a", "-n"]) }
    function lookAtWindows(): void { WindowPreviewService.captureIds((NiriService.windows ?? []).map(w => w.id)) }
    function setMode(m: string): void {
        root.mode = m
        if (m === "window") root.lookAtWindows()
        if (root.scene) root.scene.setTool("select")
    }
    function cancel(): void {
        root.open = false
        Quickshell.execDetached(["rm", "-f", root.frozen])
    }
    // The keys and the buttons of the shell: an area is dragged, a window or the screen is taken at once.
    function start(mode: string): void {
        if (root.open || root.busy) { if (root.open) root.setMode(mode); return }
        if (root.quick && mode !== "region") root.pending = root.letGo
        root.begin(mode)
        if (!root.busy) root.pending = ""          // nothing was frozen: locked, for example
    }
    // A click takes the window under it. niri only tells where floating windows are, and with one column there is only one it can be;
    // otherwise the windows are shown to pick from.
    function click(x: real, y: real): void {
        const ws = (NiriService.allWorkspaces ?? []).find(w => w.is_active && w.output === root.outName)
        const here = (NiriService.windows ?? []).filter(w => w.workspace_id === ws?.id)
        const over = here.filter(w => w.is_floating && w.layout?.tile_pos_in_workspace_view && w.layout.tile_size).filter(w => {
            const p = w.layout.tile_pos_in_workspace_view, z = w.layout.tile_size
            return x >= p[0] && x < p[0] + z[0] && y >= p[1] && y < p[1] + z[1]
        }).sort((a, b) => (b.is_focused - a.is_focused) || (b.focus_timestamp?.secs ?? 0) - (a.focus_timestamp?.secs ?? 0))
        const tiled = here.filter(w => !w.is_floating)
        const it = over[0] ?? (tiled.length === 1 ? tiled[0] : null)
        root.setMode("window")
        if (it) { root.windowId = it.id; root.run(root.letGo) }
    }

    // Record what is chosen: the area, the window or the screen. The overlay has to be gone first.
    readonly property var shots: Config.options?.bars?.shots ?? ({})
    function flip(key: string): void { Config.setNestedValue("bars.shots." + key, !root.shots[key]) }
    function setVideo(on: bool): void {
        if (on && BarTools.recordPhase !== "idle") return
        root.video = on
        if (on && root.scene) root.scene.setTool("select")
    }
    function record(): void {
        if (!root.ready || root.busy || root.exporting || BarTools.recordPhase !== "idle") return
        const o = root.screenObj, area = root.mode === "region" && root.hasRegion
        const even = v => Math.round(v) - Math.round(v) % 2                 // the video format wants even sizes
        const box = area ? { x: Math.round(root.selX), y: Math.round(root.selY), width: even(root.selW), height: even(root.selH) } : null
        const mode = root.mode === "window" ? "window" : area ? "area" : "screen"
        later.args = [mode, mode === "window" ? String(root.windowId) : mode === "screen" ? root.outName : (o.x + box.x) + "," + (o.y + box.y) + " " + box.width + "x" + box.height, root.outName, box]
        root.cancel()
        later.restart()
    }
    Timer { id: later; property var args: []; interval: 200; onTriggered: BarTools.record(...args) }
    RecordOverlay {}
    RecordPill {}
    RecordCard { id: taped }
    Connections { target: BarTools; function onRecorded(file, ok, why) { taped.show(file, ok, why) } }
    function go(): void { if (root.video) root.record(); else root.run(root.quick ? root.letGo : root.usual) }        // Space, Enter, a click on a window

    // Every script below starts with this: the folder exists, and a step that fails says so.
    readonly property string prelude: "set -o pipefail; fail() { notify-send -a Screenshot -u critical 'Screenshot failed' \"$1\"; }; mkdir -p \"" + root.shotsDir + "\"; "

    // action: copy | save | edit (edit is for window shots: they open in the editor window)
    function run(action: string): void {
        if (!root.ready || root.busy || root.exporting) return
        Ilya.Sounds.shot("shutter")
        const ts = Qt.formatDateTime(new Date(), "yyyy-MM-dd HH-mm-ss")
        const savePath = root.shotsDir + "/" + ts + ".png"
        const tmp = root.runtime + "/umbra-shot-last-" + root.seq + ".png"
        const out = action === "save" ? savePath : tmp
        const copy = "wl-copy -t image/png < \"" + out + "\""
        const done = (path, saved) => "{ qs ipc --pid " + Quickshell.processId + " call screenshot done \"" + path + "\" " + (saved ? "yes" : "no") + " >/dev/null 2>&1 || notify-send -a Screenshot -i \"" + path + "\" '" + (saved ? "Screenshot saved" : "Screenshot copied") + "'; }"
        const note = done(out, action === "save")
        if (root.mode === "window") {
            // A window is rendered by niri itself.
            // niri answers before the picture is written, so wait for the file to be whole.
            const wait = "for i in $(seq 40); do magick identify \"" + out + "\" >/dev/null 2>&1 && break; sleep 0.05; done; [ -s \"" + out + "\" ]"
            const make = "rm -f \"" + out + "\"; niri msg action screenshot-window --id " + root.windowId + " --path \"" + out + "\"" + (root.shots.shotPointer ? " --show-pointer true" : "")
            let after = ""
            if (action === "edit") after = "qs ipc --pid " + Quickshell.processId + " call screenshot edit \"" + out + "\""
            else after = copy + "; " + note
            root.open = false
            Quickshell.execDetached(["bash", "-c", root.prelude + make + " >/dev/null && { " + wait + "; } && { " + after + "; } || fail 'The window could not be captured'; rm -f \"" + root.frozen + "\""])
            return
        }
        // Like grim: one pipeline from the frozen pixels, cropped once, PNG at the fastest setting, and the
        // overlay is gone the moment the key is pressed. Marks are the only reason to grab the scene first.
        const sc = root.screenObj.devicePixelRatio || 1
        const whole = root.mode !== "region" || !root.hasRegion
        const frozenNow = root.frozen
        const full = root.runtime + "/umbra-shot-full-" + root.seq + ".ppm"
        const pipeline = src => {
            const x = whole ? 0 : Math.round(root.selX * sc), y = whole ? 0 : Math.round(root.selY * sc)
            const w = whole ? Math.round(root.screenObj.width * sc) : Math.round(root.selW * sc), h = whole ? Math.round(root.screenObj.height * sc) : Math.round(root.selH * sc)
            const crop = "magick \"" + src + "\" -crop " + w + "x" + h + "+" + x + "+" + y + " +repage -define png:compression-level=1"
            let script
            if (action === "save") script = crop + " \"" + savePath + "\" && { wl-copy -t image/png < \"" + savePath + "\"; " + done(savePath, true) + "; }"
            else script = crop + " \"" + tmp + "\" && { wl-copy -t image/png < \"" + tmp + "\"; " + done(tmp, false) + "; }"
            script += " || fail '" + (action === "save" ? "It could not be saved" : "It could not be copied") + "'"
            script += "; rm -f \"" + frozenNow + "\" \"" + full + "\""
            root.open = false
            Quickshell.execDetached(["bash", "-c", root.prelude + script])
        }
        const item = root.scene
        if (!item || !item.hasMarks) { pipeline(frozenNow); return }
        root.exporting = true
        item.grabToImage(r => {
            root.exporting = false
            pipeline(r.saveToFile(full) ? full : frozenNow)
        }, Qt.size(Math.round(item.width * sc), Math.round(item.height * sc)))
    }

    Process {
        id: grab
        onExited: (code) => {
            root.busy = false
            if (code === 0 && root.pending !== "") {
                // straight through: nothing to choose, so nothing is shown
                const act = root.pending, q = root.pendingRect
                root.pending = ""; root.pendingRect = null
                if (q) root.sel = Qt.rect(q[0], q[1], q[2], q[3])
                root.run(act)
            } else if (code === 0) root.open = true
            else { root.pending = ""; root.pendingRect = null; Quickshell.execDetached(["notify-send", "-a", "Screenshot", "-u", "critical", "Screenshot failed", "The screen could not be captured (grim)"]) }
        }
    }

    // The screenshot keys arrive through a FIFO (scripts/screenshot-key.sh): a few milliseconds, where a
    // `qs ipc` call takes close to a tenth of a second. `exec cat` ends when a writer closes, then listens again.
    Process {
        id: keyPipe
        running: true
        command: ["sh", "-c", "f=\"$XDG_RUNTIME_DIR/umbra-screenshot\"; pkill -f \"^cat $f\\$\" 2>/dev/null; [ -p \"$f\" ] || { rm -f \"$f\"; mkfifo -m 600 \"$f\"; }; exec cat \"$f\""]
        stdout: SplitParser {
            onRead: line => {
                const c = line.trim()
                if (c === "last") root.editLast()
                else if (c === "region" || c === "screen" || c === "window") root.start(c)
            }
        }
        onExited: reopen.start()
    }
    Timer { id: reopen; interval: 2; onTriggered: keyPipe.running = true }

    ScreenshotEditor { id: editor }
    ShotCard { id: corner; onEdit: path => editor.edit(path) }

    // The newest picture in the folder, in the editor; with none there yet, the menu.
    function editLast(): void { if (!root.open && !root.busy && !newest.running) newest.running = true }
    Process {
        id: newest
        command: ["bash", "-c", "shopt -s nullglob nocaseglob; f=(\"$1\"/*.png \"$1\"/*.jpg \"$1\"/*.jpeg \"$1\"/*.webp); (( ${#f[@]} )) && ls -t -- \"${f[@]}\" | head -n 1", "sh", root.shotsDir]
        stdout: StdioCollector { onStreamFinished: { const p = text.trim(); if (p.length > 0) editor.edit(p); else root.begin("region") } }
    }

    IpcHandler {
        target: "screenshot"
        function open(): void { root.begin("region") }
        function region(): void { root.begin("region") }
        function window(): void { root.start("window") }
        function screen(): void { root.start("screen") }
        // the same bar, on its Video half
        function video(): void { root.begin("region", true) }
        function pause(): void { BarTools.pauseRecording() }
        // the card of a finished video again
        function clip(path: string): void { taped.show(path, true, "") }
        function cancel(): void { root.cancel() }
        function edit(path: string): void { editor.edit(path) }
        function last(): void { root.editLast() }
        // start or stop recording the whole screen
        function record(): void { BarTools.toggleRecording() }
        // the scripts say when a shot is ready
        function done(path: string, saved: string): void { corner.show(path, saved === "yes"); if (root.words) { root.words = false; corner.read() } }
        // For scripts and fixed-area keybinds: take the area x, y, w, h straight away; action: copy or save.
        function area(x: int, y: int, w: int, h: int, action: string): void {
            if (root.open || root.busy) return
            root.pendingRect = [x, y, w, h]
            root.pending = action
            root.begin("region")
        }
        // mode: screen or window (the focused one); action: copy or save.
        function take(mode: string, action: string): void {
            if (root.open || root.busy) return
            root.pending = action
            root.begin(mode)
        }
    }

    Variants {
        model: root.open || root.busy ? Quickshell.screens : []

        PanelWindow {
            id: win
            required property var modelData
            visible: root.open && win.modelData.name === root.outName
            screen: modelData
            // Opaque: a full-screen surface that is not see-through is cheaper to put on screen.
            color: "#000000"
            exclusionMode: ExclusionMode.Ignore
            anchors { left: true; right: true; top: true; bottom: true }
            WlrLayershell.namespace: "quickshell:umbra-screenshot"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: win.visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

            readonly property bool direct: root.quick && !root.video          // no tools: letting go is all there is
            readonly property bool annotating: marks.tool !== "select"
            readonly property bool whole: root.mode === "screen"
            readonly property bool cut: root.mode === "region" && root.hasRegion
            // The rectangle that will be saved, in the overlay's pixels.
            readonly property rect area: win.whole ? Qt.rect(0, 0, win.width, win.height) : Qt.rect(root.selX, root.selY, root.selW, root.selH)

            // Pointer positions at the very edge snap to the edge, so the area can reach the corners.
            function snapTo(v: real, max: real): real { return v <= 3 ? 0 : (v >= max - 3 ? max : v) }

            // ---- The scene: the frozen screen and the marks on it (this is what gets saved)
            Item {
                id: scene
                anchors.fill: parent
                readonly property bool hasMarks: marks.items.length > 0
                function setTool(t: string): void { marks.tool = t }
                Image {
                    id: shot
                    anchors.fill: parent
                    source: win.visible ? "file://" + root.frozen : ""
                    cache: false
                    fillMode: Image.Stretch
                }
                AnnotationLayer {
                    id: marks
                    anchors.fill: parent
                    tool: "select"
                    imageSource: shot.source
                    active: root.mode !== "window" && win.annotating && (win.cut || win.whole)
                    onTextFinished: keys.forceActiveFocus()
                }
            }
            onVisibleChanged: {
                if (visible) {
                    root.scene = scene
                    marks.clearAll()
                    marks.tool = "select"
                    keys.forceActiveFocus()
                } else if (root.scene === scene) root.scene = null
            }

            // ---- What is not in the picture is dimmed, so the frozen screen can't be taken for the real one
            Item {
                id: shade
                anchors.fill: parent
                visible: root.mode === "region"
                readonly property color ink: Qt.rgba(0, 0, 0, 0.45)
                readonly property rect r: win.cut || area.pressed ? win.area : Qt.rect(0, 0, 0, 0)
                Rectangle { color: shade.ink; width: parent.width; height: shade.r.y }
                Rectangle { color: shade.ink; y: shade.r.y; width: shade.r.x; height: shade.r.height }
                Rectangle { color: shade.ink; x: shade.r.x + shade.r.width; y: shade.r.y; width: parent.width - x; height: shade.r.height }
                Rectangle { color: shade.ink; y: shade.r.y + shade.r.height; width: parent.width; height: parent.height - y }
            }

            // ---- The selection: border, size and handles
            Item {
                visible: win.cut
                x: root.selX; y: root.selY; width: root.selW; height: root.selH
                Rectangle { anchors.fill: parent; color: "transparent"; border.width: 2; border.color: BarStyle.accent }
                Repeater {
                    model: win.annotating || (root.quick && !root.video) ? [] : [[0, 0], [0.5, 0], [1, 0], [0, 0.5], [1, 0.5], [0, 1], [0.5, 1], [1, 1]]
                    delegate: Rectangle {
                        required property var modelData
                        width: 10; height: 10; radius: 3
                        x: parent.width * modelData[0] - 5; y: parent.height * modelData[1] - 5
                        color: BarStyle.accent
                    }
                }
                Rectangle {
                    x: 0; y: root.selY > 40 ? -height - 8 : 8
                    width: sizeText.implicitWidth + 18; height: 24; radius: BarStyle.radiusSmall
                    color: BarStyle.surface
                    BarText { id: sizeText; anchors.centerIn: parent; font.pixelSize: BarStyle.px(12); text: Math.round(root.selW * (root.screenObj.devicePixelRatio || 1)) + " × " + Math.round(root.selH * (root.screenObj.devicePixelRatio || 1)) }
                }
            }

            // ---- Drawing and adjusting the area (the select tool)
            MouseArea {
                id: area
                anchors.fill: parent
                enabled: root.mode === "region" && !win.annotating
                cursorShape: Qt.CrossCursor
                property string kind: ""
                property real px: 0
                property real py: 0
                property real lx: 0
                property real ly: 0
                property bool spaceDown: false       // holding Space while dragging carries the box along, as in slurp
                property rect s0: Qt.rect(0, 0, 0, 0)

                function hit(x: real, y: real): string {
                    if (!root.hasRegion) return ""
                    const g = 10
                    const l = Math.abs(x - root.selX) <= g, r = Math.abs(x - (root.selX + root.selW)) <= g
                    const t = Math.abs(y - root.selY) <= g, b = Math.abs(y - (root.selY + root.selH)) <= g
                    const inX = x >= root.selX - g && x <= root.selX + root.selW + g
                    const inY = y >= root.selY - g && y <= root.selY + root.selH + g
                    if (!inX || !inY) return ""
                    const hx = l ? "l" : (r ? "r" : ""), hy = t ? "t" : (b ? "b" : "")
                    return hy + hx
                }
                onPressed: m => {
                    const h = hit(m.x, m.y)
                    px = win.snapTo(m.x, win.width); py = win.snapTo(m.y, win.height)
                    lx = m.x; ly = m.y
                    s0 = Qt.rect(root.selX, root.selY, root.selW, root.selH)
                    if (h === "") { kind = "new"; root.sel = Qt.rect(px, py, 0, 0) }
                    else kind = h
                }
                onPositionChanged: m => {
                    if (!pressed) return
                    const W = win.width, H = win.height
                    const cx = win.snapTo(Math.max(0, Math.min(W, m.x)), W), cy = win.snapTo(Math.max(0, Math.min(H, m.y)), H)
                    if (spaceDown && kind !== "") {
                        // Move the whole box; the corner you were pulling moves with it.
                        const dx = Math.max(-root.selX, Math.min(W - root.selX - root.selW, m.x - lx))
                        const dy = Math.max(-root.selY, Math.min(H - root.selY - root.selH, m.y - ly))
                        root.sel = Qt.rect(root.selX + dx, root.selY + dy, root.selW, root.selH)
                        px += dx; py += dy
                        s0 = Qt.rect(s0.x + dx, s0.y + dy, s0.width, s0.height)
                        lx = m.x; ly = m.y
                        return
                    }
                    lx = m.x; ly = m.y
                    if (kind === "new") {
                        root.sel = Qt.rect(Math.min(px, cx), Math.min(py, cy), Math.abs(cx - px), Math.abs(cy - py))
                    } else if (kind !== "") {
                        let x0 = s0.x, y0 = s0.y, x1 = s0.x + s0.width, y1 = s0.y + s0.height
                        if (kind.includes("l")) x0 = cx
                        if (kind.includes("r")) x1 = cx
                        if (kind.includes("t")) y0 = cy
                        if (kind.includes("b")) y1 = cy
                        root.sel = Qt.rect(Math.min(x0, x1), Math.min(y0, y1), Math.abs(x1 - x0), Math.abs(y1 - y0))
                    }
                }
                onReleased: m => {
                    const fresh = kind === "new"
                    kind = ""; spaceDown = false
                    if (!fresh || !root.quick || root.video) return
                    if (root.hasRegion) root.run(root.letGo)
                    else if (Math.abs(m.x - px) < 5 && Math.abs(m.y - py) < 5) root.click(m.x, m.y)
                }
                onCanceled: { kind = ""; spaceDown = false }
            }

            // ---- A closer look at the corner being pulled
            ClippingRectangle {
                id: loupe
                readonly property real at: 7
                visible: area.pressed && area.kind !== "" && !area.spaceDown
                width: 132; height: 132; radius: 66; color: "#000000"
                x: area.lx + 26 + width > win.width ? area.lx - width - 26 : area.lx + 26
                y: area.ly + 26 + height > win.height ? area.ly - height - 26 : area.ly + 26
                ShaderEffectSource {
                    anchors.fill: parent; sourceItem: loupe.visible ? shot : null; smooth: false
                    textureSize: Qt.size(Math.ceil(width / loupe.at), Math.ceil(height / loupe.at))
                    sourceRect: Qt.rect(area.lx - width / loupe.at / 2, area.ly - height / loupe.at / 2, width / loupe.at, height / loupe.at)
                }
                Rectangle { anchors.centerIn: parent; width: 1.5; height: parent.height; color: BarStyle.accent; opacity: 0.8 }
                Rectangle { anchors.centerIn: parent; width: parent.width; height: 1.5; color: BarStyle.accent; opacity: 0.8 }
            }
            GlassPane { visible: loupe.visible; x: loupe.x; y: loupe.y; width: 132; height: 132; radius: 66; color: "transparent" }

            // ---- Window mode: the windows to pick from
            Rectangle { anchors.fill: parent; visible: root.mode === "window"; color: "#000000"; opacity: 0.55 }
            Flickable {
                id: winList
                visible: root.mode === "window"
                anchors { fill: parent; topMargin: 60; bottomMargin: 110 }
                contentHeight: Math.max(height, tiles.height); boundsBehavior: Flickable.StopAtBounds; clip: true
                readonly property var all: win.visible ? (NiriService.windows ?? []) : []
                readonly property int across: Math.max(1, Math.min(4, Math.ceil(Math.sqrt(all.length))))
                readonly property real cell: Math.min(480, (win.width - 160 - (across - 1) * 20) / across)
                Grid {
                    id: tiles
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: Math.max(0, Math.round((winList.height - height) / 2))
                    columns: winList.across; spacing: 20
                    Repeater {
                        model: winList.all
                        delegate: Item {
                            id: one
                            required property var modelData
                            readonly property bool picked: root.windowId === modelData.id
                            width: winList.cell; height: Math.round(width * 0.6) + 34
                            scale: picked ? 1.02 : 1
                            Behavior on scale { NumberAnimation { duration: BarStyle.motionFast } }
                            ClippingRectangle {
                                width: parent.width; height: parent.height - 34; radius: BarStyle.radiusMedium; color: BarStyle.surface
                                Image { id: pic; anchors.fill: parent; source: { WindowPreviewService.previewCache; return WindowPreviewService.getPreviewUrl(one.modelData.id) } fillMode: Image.PreserveAspectCrop; verticalAlignment: Image.AlignTop; asynchronous: true; sourceSize.width: 960 }
                                SmartAppIcon { visible: pic.status !== Image.Ready; anchors.centerIn: parent; icon: AppSearch.lookupDesktopEntry(one.modelData.app_id ?? "")?.icon || AppSearch.guessIcon(one.modelData.app_id ?? ""); iconSize: 48 }
                            }
                            Rectangle { width: parent.width; height: parent.height - 34; radius: BarStyle.radiusMedium; color: "transparent"; border.width: one.picked ? 3 : 0; border.color: BarStyle.accent }
                            BarText { y: parent.height - 26; width: parent.width; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight; color: one.picked ? "white" : "#ccffffff"; text: one.modelData.title || one.modelData.app_id || "Window" }
                            HoverHandler { onHoveredChanged: if (hovered) root.windowId = one.modelData.id }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { root.windowId = one.modelData.id; root.go() } }
                        }
                    }
                }
                function step(by: int): void {
                    const ids = all.map(w => w.id), at = ids.indexOf(root.windowId)
                    if (ids.length > 0) root.windowId = ids[Math.max(0, Math.min(ids.length - 1, at + by))]
                }
            }

            // ---- Keys
            Item {
                id: keys
                focus: true
                property bool spaceFired: false
                property double openedAt: 0
                Connections { target: win; function onVisibleChanged() { if (win.visible) { keys.spaceFired = false; keys.openedAt = Date.now(); keys.forceActiveFocus() } } }
                Keys.onPressed: event => {
                    const ctrl = event.modifiers & Qt.ControlModifier
                    if (event.key === Qt.Key_Space) {
                        // A Space still held from typing arrives as an auto-repeat, so a repeat counts too, once,
                        // after a short moment (so a key still down while the overlay opens does not fire at once).
                        if (area.pressed) area.spaceDown = true
                        else if (!keys.spaceFired && (!event.isAutoRepeat || Date.now() - keys.openedAt > 250)) {
                            keys.spaceFired = true
                            root.go()
                        }
                    }
                    else if (event.key === Qt.Key_Escape) root.cancel()
                    else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) root.go()
                    else if (ctrl && event.key === Qt.Key_S) { if (!root.video) root.run("save") }
                    else if (ctrl && event.key === Qt.Key_C) { if (!root.video) root.run("copy") }
                    else if (ctrl && event.key === Qt.Key_Z) marks.undo()
                    else if (ctrl && event.key === Qt.Key_Y) marks.redo()
                    else if (root.quick && !root.video && event.key === Qt.Key_3) { root.setMode("screen"); root.go() }
                    else if (root.quick && !root.video && event.key === Qt.Key_T) root.words = !root.words
                    else if (root.quick && !root.video && event.key === Qt.Key_C) root.pickColour()
                    else if (event.key === Qt.Key_1) root.setMode("region")
                    else if (event.key === Qt.Key_2) root.setMode("window")
                    else if (event.key === Qt.Key_3) root.setMode("screen")
                    else if (event.key === Qt.Key_V) root.setVideo(!root.video)
                    else if (root.video && event.key === Qt.Key_P) root.flip("pointer")
                    else if (root.video && event.key === Qt.Key_A) root.flip("sound")
                    else if (root.video && event.key === Qt.Key_M) root.flip("mic")
                    else if ([Qt.Key_Left, Qt.Key_Right, Qt.Key_Up, Qt.Key_Down].includes(event.key)) {
                        const dx = event.key === Qt.Key_Left ? -1 : event.key === Qt.Key_Right ? 1 : 0, dy = event.key === Qt.Key_Up ? -1 : event.key === Qt.Key_Down ? 1 : 0
                        if (root.mode === "window") winList.step(dx + dy * winList.across)
                        else if (win.cut) {
                            const by = ctrl ? 10 : 1, q = root.sel
                            root.sel = event.modifiers & Qt.ShiftModifier
                                ? Qt.rect(q.x, q.y, Math.max(10, Math.min(win.width - q.x, q.width + dx * by)), Math.max(10, Math.min(win.height - q.y, q.height + dy * by)))
                                : Qt.rect(Math.max(0, Math.min(win.width - q.width, q.x + dx * by)), Math.max(0, Math.min(win.height - q.height, q.y + dy * by)), q.width, q.height)
                        }
                    }
                    else if (root.mode === "window" || root.video || root.quick) return
                    else if (event.key === Qt.Key_S ) marks.tool = "select"
                    else if (event.key === Qt.Key_B) marks.tool = "brush"
                    else if (event.key === Qt.Key_I) marks.tool = "line"
                    else if (event.key === Qt.Key_Z) marks.tool = "arrow"
                    else if (event.key === Qt.Key_R) marks.tool = "rect"
                    else if (event.key === Qt.Key_E) marks.tool = "ellipse"
                    else if (event.key === Qt.Key_T) marks.tool = "text"
                    else if (event.key === Qt.Key_M) marks.tool = "marker"
                    else if (event.key === Qt.Key_U) marks.tool = "blur"
                    else if (event.key === Qt.Key_G) marks.tool = "highlight"
                    else return
                    event.accepted = true
                }
                Keys.onReleased: event => { if (event.key === Qt.Key_Space && !event.isAutoRepeat) { area.spaceDown = false; keys.spaceFired = false } }
            }

            // ---- One slim row under the selection: pen, copy, save. The pen opens the drawing tools.
            GlassPane {
                id: dock
                visible: win.cut && !root.video && !root.quick && area.kind === ""
                width: bar.implicitWidth + 12
                height: bar.implicitHeight + 12
                radius: BarStyle.radiusMedium
                color: BarStyle.surface
                x: Math.max(12, Math.min(win.width - width - 12, win.area.x + win.area.width / 2 - width / 2))
                y: {
                    const below = win.area.y + win.area.height + 8
                    if (below + height + 12 <= win.height) return below
                    const above = win.area.y - height - 8
                    if (above >= 12) return above
                    return win.height - height - 24
                }
                MouseArea { anchors.fill: parent }

                Column {
                    id: bar
                    x: 6; y: 6
                    spacing: 6
                    Row {
                        spacing: 4
                        ShotButton { icon: "edit"; tip: win.annotating ? "Stop drawing  (S)" : "Draw on it"; on: win.annotating; onTapped: marks.tool = win.annotating ? "select" : "arrow" }
                        AnnotationTools { visible: win.annotating; ann: marks }
                        ShotButton { icon: "content_copy"; tip: root.usual === "copy" ? "Copy  (Space or Enter)" : "Copy  (Ctrl+C)"; onTapped: root.run("copy") }
                        ShotButton { icon: "save"; tip: root.usual === "save" ? "Save  (Space or Enter)" : "Save  (Ctrl+S)"; onTapped: root.run("save") }
                        ShotButton { icon: "close"; tip: "Cancel  (Esc)"; onTapped: root.cancel() }
                    }
                    AnnotationStyle { visible: win.annotating; ann: marks }
                }
            }

            // ---- The bar: there from the start, out of the way while you drag
            GlassPane {
                id: mainBar
                readonly property bool on: area.kind === "" && !(dock.visible && dock.y + dock.height > y - 8 && dock.x < x + width && dock.x + dock.width > x)
                width: mainCol.width + 16; height: mainCol.height + 16
                radius: BarStyle.radiusLarge; color: Qt.alpha(BarStyle.surface, 0.94)
                x: Math.round((win.width - width) / 2); y: win.height - height - 28 + (1 - opacity) * 20
                opacity: on ? 1 : 0; visible: opacity > 0.01
                Behavior on opacity { NumberAnimation { duration: BarStyle.motionFast } }
                MouseArea { anchors.fill: parent }
                component Gap: Item { width: 13; height: 40; Rectangle { anchors.centerIn: parent; width: 1; height: 22; color: BarStyle.border } }
                component Named: BarButton {
                    id: nb
                    property string icon
                    property string label
                    tone: "plain"; width: nbRow.width + 26; height: 40; radius: BarStyle.radiusMedium
                    Row {
                        id: nbRow
                        anchors.centerIn: parent; spacing: 7
                        BarIcon { anchors.verticalCenter: parent.verticalCenter; name: nb.icon; size: 20; color: nb.ink }
                        BarText { visible: nb.label !== ""; anchors.verticalCenter: parent.verticalCenter; text: nb.label; color: nb.ink; font.weight: Font.DemiBold }
                    }
                }
                component Half: Item {
                    id: half
                    property string icon
                    property string label
                    property bool on: false
                    readonly property color ink: on ? BarStyle.inkOnAccent : halfHov.hovered ? BarStyle.text : BarStyle.subtext
                    signal tapped()
                    width: halfRow.width + 26; height: 34
                    Row {
                        id: halfRow
                        anchors.centerIn: parent; spacing: 7
                        BarIcon { anchors.verticalCenter: parent.verticalCenter; name: half.icon; size: 19; fill: half.on ? 1 : 0; color: half.ink }
                        BarText { anchors.verticalCenter: parent.verticalCenter; text: half.label; font.weight: Font.DemiBold; color: half.ink }
                    }
                    HoverHandler { id: halfHov; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: half.tapped() }
                }
                Column {
                    id: mainCol
                    x: 8; y: 8; spacing: 6
                    Row {
                        spacing: 2
                        // the two halves
                        Rectangle {
                            width: halves.width + 6; height: 40; radius: BarStyle.radiusMedium; color: BarStyle.card
                            Rectangle {
                                readonly property Item on: root.video ? vidHalf : picHalf
                                x: 3 + on.x; y: 3; width: on.width; height: 34; radius: BarStyle.radiusMedium - 3; color: BarStyle.accent
                                Behavior on x { NumberAnimation { duration: BarStyle.motionNormal; easing.type: Easing.OutCubic } }
                                Behavior on width { NumberAnimation { duration: BarStyle.motionNormal; easing.type: Easing.OutCubic } }
                            }
                            Row {
                                id: halves
                                x: 3; y: 3
                                Half { id: picHalf; icon: "photo_camera"; label: "Photo"; on: !root.video; onTapped: root.setVideo(false) }
                                Half { id: vidHalf; opacity: BarTools.recordPhase === "idle" ? 1 : 0.4; icon: "videocam"; label: BarTools.recordPhase === "idle" ? "Video" : "Recording"; on: root.video; onTapped: root.setVideo(true) }
                            }
                        }
                        Gap {}
                        Named { visible: !win.direct || root.mode !== "region"; icon: "screenshot_region"; label: win.direct ? "" : "Area"; toggled: root.mode === "region"; onTapped: root.setMode("region") }
                        Named { icon: "select_window"; label: win.direct ? "" : "Window"; toggled: root.mode === "window"; onTapped: root.setMode("window") }
                        Named { icon: "desktop_windows"; label: win.direct ? "" : "Screen"; toggled: root.mode === "screen"; onTapped: { root.setMode("screen"); if (win.direct) root.go() } }
                        Gap {}
                        Named { id: wordsBtn; visible: win.direct && !root.video; icon: "text_fields"; toggled: root.words; onTapped: root.words = !root.words; BarTip { text: "Copy the text instead  (T)"; external: wordsBtn.hovered } }
                        ShotButton { height: 40; width: 40; visible: !root.video; icon: "colorize"; tip: win.direct ? "Pick a colour  (C)" : "Pick a colour"; onTapped: root.pickColour() }
                        Named { id: sndBtn; visible: root.video; icon: root.shots.sound ? "volume_up" : "volume_off"; label: "Sound"; toggled: root.shots.sound ?? true; onTapped: root.flip("sound"); BarTip { text: "What the speakers play  (A)"; external: sndBtn.hovered } }
                        Named { id: micBtn; visible: root.video; icon: root.shots.mic ? "mic" : "mic_off"; label: "Mic"; toggled: root.shots.mic ?? false; onTapped: root.flip("mic"); BarTip { text: "Your microphone  (M)"; external: micBtn.hovered } }
                        Named { id: ptrBtn; visible: root.video; icon: "arrow_selector_tool"; label: "Pointer"; toggled: root.shots.pointer ?? true; onTapped: root.flip("pointer"); BarTip { text: "Show the pointer in the video  (P)"; external: ptrBtn.hovered } }
                        Gap { visible: !win.direct }
                        ShotButton { height: 40; width: 40; visible: !win.direct && win.whole && !root.video; icon: "edit"; tip: "Draw on it"; on: win.annotating; onTapped: marks.tool = win.annotating ? "select" : "arrow" }
                        ShotButton { height: 40; width: 40; visible: !win.direct && root.mode === "window" && !root.video; icon: "edit"; tip: "Draw on it"; onTapped: root.run("edit") }
                        ShotButton { height: 40; width: 40; visible: !win.direct && !root.video; icon: "content_copy"; tip: root.usual === "copy" ? "Copy  (Space or Enter)" : "Copy  (Ctrl+C)"; onTapped: root.run("copy") }
                        ShotButton { height: 40; width: 40; visible: !win.direct && !root.video; icon: "save"; tip: root.usual === "save" ? "Save  (Space or Enter)" : "Save  (Ctrl+S)"; onTapped: root.run("save") }
                        BarButton { visible: root.video; tone: "filled"; radius: BarStyle.radiusMedium; width: recBig.width + 56; height: 40; onTapped: root.record()
                            Rectangle { x: 16; width: 11; height: 11; radius: 5.5; anchors.verticalCenter: parent.verticalCenter; color: parent.parent.ink }
                            BarText { id: recBig; x: 37; anchors.verticalCenter: parent.verticalCenter; text: "Record"; font.weight: Font.DemiBold; color: parent.parent.ink } }
                        ShotButton { height: 40; width: 40; icon: "close"; tip: "Cancel  (Esc)"; onTapped: root.cancel() }
                    }
                    AnnotationTools { visible: win.whole && win.annotating; ann: marks }
                    AnnotationStyle { visible: win.whole && win.annotating; ann: marks }
                }
            }
            BarText {
                visible: root.mode === "region" && !root.hasRegion && mainBar.visible
                x: Math.round((win.width - width) / 2); y: mainBar.y - 34
                text: root.words && !root.video ? "Drag over the text" : root.video ? "Drag over what to record, or press Record for the whole screen" : win.direct ? "Drag a box, or click a window. Enter takes everything" : "Drag over what you want"; color: "white"; style: Text.Raised; styleColor: "#99000000"
            }
        }
    }
}
