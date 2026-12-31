import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets
import qs
import qs.services

// The video just recorded, in the corner: play, copy, show it in its folder, cut the ends off, make a GIF, or throw it
// away. It stays while the pointer is on it or something is being made. When a recording failed, it says why.
Scope {
    id: root
    property string path: ""
    property bool ok: true
    property string why: ""
    property bool shown: false
    property bool alive: false
    property bool cutting: false                // the film strip with the two handles is open
    property string doing: ""                   // what is being made right now
    property string note: ""                    // what just happened
    property real length: 0
    property real ratio: 1.6
    property int frame: 0                       // which of the small pictures is shown large
    property int look: 0                        // the small pictures are in a folder of their own for every video
    property bool first: false                  // the first picture is there
    property bool ready: false                  // all of them are
    property real from: 0                       // seconds
    property real to: 0
    readonly property string film: BarTools.runDir + "/umbra-clip-" + look
    readonly property string script: Quickshell.shellPath("scripts/clip.sh")
    readonly property string name: path.slice(path.lastIndexOf("/") + 1)

    // it would be in the next video
    Connections { target: BarTools; function onRecordPhaseChanged() { if (BarTools.recordPhase === "counting" || BarTools.recordPhase === "starting") root.shown = false } }
    onShownChanged: if (shown) { gone.stop(); alive = true } else gone.restart()
    Timer { id: gone; interval: BarStyle.ms(160) + 40; onTriggered: { root.alive = false; root.clean() } }
    Timer { id: leave; interval: 9000; onTriggered: if (!root.cutting && root.doing === "") root.shown = false; else restart() }

    function clean(): void { if (root.look > 0) Quickshell.execDetached(["rm", "-rf", "--", root.film]) }
    function show(file: string, ok: bool, why: string): void {
        root.clean()
        root.first = false; root.ready = false; root.cutting = false; root.frame = 0; root.look = Date.now() % 1000000000; root.note = ""; root.length = 0; root.from = 0; root.to = 0
        root.path = file; root.ok = ok; root.why = why; root.shown = true; leave.restart()
        if (ok) { looker.running = false; looker.command = [root.script, "look", file, root.film, "8"]; looker.running = true }
    }
    Process {
        id: looker
        stdout: SplitParser { onRead: line => {
            if (line === "first") root.first = true
            else if (line === "all") root.ready = true
            else { const n = line.trim().split(/\s+/).map(Number); if (n.length >= 3 && n[0] > 0) { root.ratio = n[1] / n[2]; root.length = n[0]; root.to = n[0] } }
        } }
    }
    // cut or gif, from what the handles say
    function make(what: string): void {
        if (root.doing !== "" || !root.ready) return
        root.doing = what; root.note = ""
        maker.command = [root.script, what, root.path, root.from.toFixed(3), root.to.toFixed(3)]
        maker.running = true
    }
    Process {
        id: maker
        property string made: ""
        stdout: StdioCollector { onStreamFinished: maker.made = text.trim() }
        onExited: code => {
            const what = root.doing
            root.doing = ""; leave.restart()
            if (code !== 0 || maker.made === "") { root.note = what === "gif" ? "The GIF could not be made" : "It could not be cut"; return }
            if (what === "cut") { root.show(maker.made, true, ""); root.note = "Saved as a new video" }
            else { Quickshell.execDetached(["sh", "-c", "printf 'file://%s\\r\\n' \"$1\" | wl-copy -t text/uri-list", "sh", encodeURI(maker.made)]); root.note = "GIF saved and copied" }
        }
    }
    function copy(): void { Quickshell.execDetached(["sh", "-c", "printf 'file://%s\\r\\n' \"$1\" | wl-copy -t text/uri-list", "sh", encodeURI(root.path)]); root.note = "Copied, paste it anywhere"; leave.restart() }
    function bin(): void { Quickshell.execDetached(["gio", "trash", "--", root.path]); root.shown = false }
    function stamp(s: real): string { return Math.floor(s / 60) + ":" + (s % 60 < 10 ? "0" : "") + (s % 60).toFixed(1) }

    LazyLoader {
        active: root.alive
        PanelWindow {
            id: win
            property real out: 0
            Component.onCompleted: out = Qt.binding(() => root.shown ? 1 : 0)
            Behavior on out { NumberAnimation { duration: BarStyle.ms(root.shown ? 260 : 160); easing.type: root.shown ? Easing.OutCubic : Easing.InCubic } }
            screen: Quickshell.screens.find(s => s.name === NiriService.currentOutput) ?? Quickshell.screens[0]
            color: "transparent"; exclusionMode: ExclusionMode.Ignore
            anchors { right: true; bottom: true }
            implicitWidth: 420; implicitHeight: 480
            WlrLayershell.layer: WlrLayer.Overlay; WlrLayershell.namespace: "quickshell:umbra-record-card"
            mask: Region { item: card }
            SoftWallpaper { id: wall; screen: Qt.size(win.screen.width, win.screen.height); on: BarStyle.blur }
            GlassPane {
                id: card
                backdrop: wall.ready ? wall : null; bend: 0; origin: Qt.point(wall.width - win.width + x, wall.height - win.height + y)
                readonly property real picH: root.ok ? Math.max(120, Math.min(220, 336 / root.ratio)) : 0
                width: 360; height: col.height + 24; radius: BarStyle.radiusLarge
                x: parent.width - (width + 20) * win.out; y: parent.height - height - 20
                HoverHandler { onHoveredChanged: if (hovered) leave.stop(); else leave.restart() }
                Column {
                    id: col
                    x: 12; y: 12; width: 336; spacing: 10
                    ClippingRectangle {
                        visible: root.ok
                        width: parent.width; height: card.picH; radius: BarStyle.radiusMedium; color: "#000000"
                        Image { anchors.fill: parent; source: root.first ? "file://" + root.film + "/" + root.frame + ".jpg" : ""; fillMode: Image.PreserveAspectFit; asynchronous: true; cache: true }
                        Rectangle {
                            anchors.centerIn: parent; width: 56; height: 56; radius: 28; color: playHov.hovered ? BarStyle.accent : "#99000000"
                            Behavior on color { ColorAnimation { duration: BarStyle.motionFast } }
                            BarIcon { anchors.centerIn: parent; name: "play_arrow"; size: 32; fill: 1; color: playHov.hovered ? BarStyle.inkOnAccent : "white" }
                        }
                        Rectangle {
                            x: 8; y: parent.height - height - 8; width: lenText.width + 16; height: 24; radius: 12; color: "#a6000000"
                            BarText { id: lenText; anchors.centerIn: parent; text: BarTools.clock(Math.round(root.cutting ? root.to - root.from : root.length)); font.pixelSize: BarStyle.px(12); color: "white" }
                        }
                        HoverHandler { id: playHov; cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: { Quickshell.execDetached(["xdg-open", root.path]); root.shown = false } }
                    }
                    Row {
                        width: parent.width; spacing: 10
                        BarIcon { visible: !root.ok; anchors.verticalCenter: parent.verticalCenter; name: "videocam_off"; size: 26; color: BarStyle.danger }
                        Column {
                            width: parent.width - (root.ok ? 0 : 36) - 42
                            BarText { width: parent.width; elide: Text.ElideRight; font.weight: Font.DemiBold; text: root.ok ? "Recording saved" : "Recording failed" }
                            BarText {
                                width: parent.width; wrapMode: root.ok ? Text.NoWrap : Text.Wrap; maximumLineCount: 5; elide: Text.ElideRight; color: BarStyle.subtext; font.pixelSize: BarStyle.px(12)
                                text: root.doing === "gif" ? "Making the GIF…" : root.doing === "cut" ? "Cutting…" : root.note || (root.ok ? root.name : root.why)
                            }
                        }
                        PanelButton { tone: "plain"; size: 32; icon: "close"; tip: "Close"; onTapped: root.shown = false }
                    }
                    // the film strip: pull the ends
                    Item {
                        id: strip
                        readonly property real at: strip.width - 24
                        visible: root.cutting; width: parent.width; height: 66
                        function x2s(x: real): real { return Math.max(0, Math.min(root.length, (x - 12) / at * root.length)) }
                        function s2x(s: real): real { return 12 + (root.length > 0 ? s / root.length : 0) * at }
                        ClippingRectangle {
                            x: 12; width: strip.at; height: 46; radius: BarStyle.radiusSmall; color: "#000000"
                            Row { Repeater { model: root.cutting ? 8 : 0; delegate: Image { required property int index; width: strip.at / 8; height: 46; source: "file://" + root.film + "/" + (index + 1) + ".jpg"; fillMode: Image.PreserveAspectCrop; asynchronous: true } } }
                            Rectangle { width: strip.s2x(root.from) - 12; height: parent.height; color: "#b3000000" }
                            Rectangle { x: strip.s2x(root.to) - 12; width: parent.width - x; height: parent.height; color: "#b3000000" }
                        }
                        Rectangle { x: strip.s2x(root.from); width: strip.s2x(root.to) - x; height: 46; color: "transparent"; border.width: 2; border.color: BarStyle.accent }
                        component Grip: Rectangle {
                            id: grip
                            property bool end: false
                            readonly property real sec: end ? root.to : root.from
                            x: strip.s2x(sec) - (end ? 0 : 12); width: 12; height: 46; radius: 4; color: BarStyle.accent
                            Rectangle { anchors.centerIn: parent; width: 2; height: 16; radius: 1; color: BarStyle.inkOnAccent }
                            MouseArea {
                                anchors { fill: parent; margins: -8 } cursorShape: Qt.SizeHorCursor; preventStealing: true
                                onPositionChanged: m => {
                                    const s = strip.x2s(mapToItem(strip, m.x, 0).x), least = Math.min(0.5, root.length)
                                    if (grip.end) root.to = Math.max(root.from + least, s); else root.from = Math.min(root.to - least, s)
                                    root.frame = Math.max(1, Math.min(8, Math.ceil((grip.end ? root.to : root.from) / root.length * 8)))
                                }
                            }
                        }
                        Grip {}
                        Grip { end: true }
                        BarText { x: 12; y: 49; text: root.stamp(root.from); font.pixelSize: BarStyle.px(11); color: BarStyle.subtext }
                        BarText { x: parent.width - width - 12; y: 49; text: root.stamp(root.to); font.pixelSize: BarStyle.px(11); color: BarStyle.subtext }
                    }
                    Row {
                        visible: root.ok && !root.cutting; spacing: 6
                        enabled: root.doing === ""; opacity: enabled ? 1 : 0.45
                        component Act: PanelButton { width: 62; height: 42; iconSize: 20; radius: BarStyle.radiusMedium }
                        Act { icon: "content_copy"; tip: "Copy the video"; onTapped: root.copy() }
                        Act { icon: "folder_open"; tip: "Show in its folder"; onTapped: { Quickshell.execDetached(["xdg-open", root.path.slice(0, root.path.lastIndexOf("/"))]); root.shown = false } }
                        Act { icon: "content_cut"; tip: "Cut off the start or the end"; onTapped: if (root.ready) root.cutting = true }
                        Act { icon: "gif_box"; tip: "Save as a GIF"; onTapped: root.make("gif") }
                        Act { icon: "delete"; tip: "Move to the trash"; onTapped: root.bin() }
                    }
                    Row {
                        id: cutRow
                        visible: root.cutting; spacing: 8
                        readonly property bool changed: root.from > 0.05 || root.to < root.length - 0.05
                        enabled: root.doing === ""; opacity: enabled ? 1 : 0.45
                        component Word: BarButton { id: wd; property string label; width: 106; height: 40; radius: BarStyle.radiusMedium; BarText { anchors.centerIn: parent; text: wd.label; color: wd.ink; font.weight: Font.DemiBold } }
                        Word { label: "Back"; onTapped: { root.cutting = false; root.from = 0; root.to = root.length; root.frame = 0; leave.restart() } }
                        Word { label: "As GIF"; onTapped: root.make("gif") }
                        Word { label: "Save cut"; tone: "filled"; opacity: cutRow.changed ? 1 : 0.4; onTapped: if (cutRow.changed) root.make("cut") }
                    }
                }
            }
        }
    }
}
