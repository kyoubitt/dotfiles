import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets
import qs
import qs.services

// The shot just taken, in the corner for a few seconds: click it to draw on it, drag it into an app or a chat, save a
// copied one, copy the text that is in it, or leave it alone. A QR code in it is read by itself.
Scope {
    id: root
    property string path: ""
    property bool saved: false
    property bool shown: false
    property bool alive: false              // still on screen, also while it slides out
    onShownChanged: if (shown) { gone.stop(); alive = true } else gone.restart()
    Timer { id: gone; interval: BarStyle.ms(140) + 40; onTriggered: root.alive = false }
    signal edit(string path)
    function show(file: string, kept: bool): void {
        root.drop()
        root.head = ""; root.said = ""; root.link = ""; root.reading = false
        root.path = file; root.saved = kept; root.shown = true; leave.restart()
        codes.running = false; codes.command = [root.script, "code", file]; codes.running = true
    }
    readonly property string script: Quickshell.shellPath("scripts/shot-read.sh")
    property bool reading: false
    property string head: ""                // what came of reading it
    property string said: ""
    property string link: ""                // what a code in it says
    readonly property bool address: /^https?:\/\/[^\s]+$/i.test(link)
    function read(): void {
        if (root.reading) return
        root.reading = true; root.head = "Reading…"; root.said = ""; leave.stop()
        reader.command = [root.script, "text", root.path]; reader.running = true
    }
    Process {
        id: reader
        stdout: StdioCollector { onStreamFinished: {
            const t = text, at = t.indexOf("\n"), how = t.slice(0, at).trim()
            root.reading = false
            root.head = how === "ok" || how === "guess" ? "Text copied" : how === "missing" ? "Cannot read text yet" : "No text found"
            root.said = how === "ok" ? t.slice(at + 1).trim() : how === "guess" ? t.slice(at + 1).trim() + "\n\nMay have mistakes: install tesseract-data-eng" : how === "missing" ? "Install tesseract and tesseract-data-eng" : ""
            leave.restart()
        } }
    }
    Process {
        id: codes
        stdout: StdioCollector { onStreamFinished: { root.link = text.trim(); if (root.link !== "") leave.restart() } }
    }
    function hide(): void { root.shown = false }
    // one that was only copied is a temporary file: it goes when the next one comes
    function drop(): void { if (root.path !== "" && !root.saved) Quickshell.execDetached(["rm", "-f", "--", root.path]); root.path = "" }
    Timer { id: leave; interval: root.link !== "" || root.said !== "" ? 9000 : 4500; onTriggered: root.shown = false }

    LazyLoader {
        active: root.alive
        PanelWindow {
            id: win
            property real out: 0
            Component.onCompleted: out = Qt.binding(() => root.shown ? 1 : 0)
            Behavior on out { NumberAnimation { duration: BarStyle.ms(root.shown ? 200 : 140); easing.type: root.shown ? BarStyle.settle : Easing.InCubic; easing.overshoot: 0.7 } }
            screen: Quickshell.screens.find(s => s.name === NiriService.currentOutput) ?? Quickshell.screens[0]
            color: "transparent"; exclusionMode: ExclusionMode.Ignore
            anchors { right: true; bottom: true }
            implicitWidth: 300; implicitHeight: 460
            WlrLayershell.layer: WlrLayer.Overlay; WlrLayershell.namespace: "quickshell:umbra-shot-card"
            mask: Region { item: card }
            SoftWallpaper { id: wall; screen: Qt.size(win.screen.width, win.screen.height); on: BarStyle.blur }
            GlassPane {
                id: card
                backdrop: wall.ready ? wall : null; bend: 0; origin: Qt.point(wall.width - win.width + x, wall.height - win.height + y)
                readonly property real ratio: pic.implicitHeight > 0 ? pic.implicitWidth / pic.implicitHeight : 1.6
                readonly property real picH: Math.max(60, Math.min(160, 228 / ratio))
                width: 248; height: picH + 20 + 38 + (told.visible ? told.height + 8 : 0); radius: BarStyle.radiusLarge
                x: parent.width - (width + 20) * win.out; y: parent.height - height - 20
                HoverHandler { id: over; onHoveredChanged: if (hovered) leave.stop(); else if (!root.reading) leave.restart() }
                ClippingRectangle {
                    id: frame
                    x: 10; y: 10; width: 228; height: card.picH; radius: BarStyle.radiusMedium; color: BarStyle.cardHigh
                    Image { id: pic; anchors.fill: parent; source: root.path === "" ? "" : "file://" + root.path; cache: false; asynchronous: true; fillMode: Image.PreserveAspectFit; sourceSize.width: 456 }
                }
                // the file itself is what gets dragged
                Item {
                    id: carried
                    Drag.active: drag.active
                    Drag.dragType: Drag.Automatic
                    Drag.supportedActions: Qt.CopyAction
                    Drag.mimeData: ({ "text/uri-list": "file://" + encodeURI(root.path) + "\r\n" })
                    Drag.onDragFinished: root.shown = false
                }
                DragHandler {
                    id: drag
                    target: null
                    onActiveChanged: if (active) frame.grabToImage(r => { carried.Drag.imageSource = r.url }, Qt.size(160, Math.round(160 / card.ratio)))
                }
                TapHandler { onTapped: p => { if (p.position.y < frame.y + frame.height) { root.shown = false; root.edit(root.path) } } }
                HoverHandler { cursorShape: Qt.PointingHandCursor }
                // what is in it: the text just copied, or what a code says. A link opens only when pressed
                Column {
                    id: told
                    visible: root.reading || root.head !== "" && root.said !== "" || root.head === "No text found" || root.link !== ""
                    x: 16; y: card.picH + 18; width: 216; spacing: 6
                    BarText { visible: root.link === "" || root.head !== ""; text: root.head; font.weight: Font.DemiBold; color: BarStyle.accent }
                    BarText { visible: root.said !== ""; width: parent.width; text: root.said; wrapMode: Text.Wrap; maximumLineCount: 5; elide: Text.ElideRight; textFormat: Text.PlainText; color: BarStyle.subtext; font.pixelSize: BarStyle.px(12) }
                    BarText { visible: root.link !== "" && root.head === ""; width: parent.width; text: root.link; wrapMode: Text.WrapAnywhere; maximumLineCount: 3; elide: Text.ElideRight; textFormat: Text.PlainText; font.pixelSize: BarStyle.px(12) }
                    Row {
                        visible: root.link !== "" && root.head === ""; spacing: 6
                        component Word: BarButton { id: wd; property string label; width: root.address ? 105 : 216; height: 32; radius: BarStyle.radiusMedium; BarText { anchors.centerIn: parent; text: wd.label; color: wd.ink; font.weight: Font.DemiBold } }
                        Word { visible: root.address; tone: "filled"; label: "Open link"; onTapped: { root.shown = false; Quickshell.execDetached(["xdg-open", root.link]) } }
                        Word { label: root.address ? "Copy link" : "Copy what it says"; onTapped: { Quickshell.execDetached(["wl-copy", "--", root.link]); root.head = "Copied"; root.said = root.link; leave.restart() } }
                    }
                }
                BarText { x: 16; y: card.height - 33; visible: root.saved || !told.visible; text: root.saved ? "Saved" : "Copied"; font.weight: Font.DemiBold }
                Row {
                    anchors.right: parent.right; anchors.rightMargin: 8; y: card.height - 38; spacing: 0
                    PanelButton { tone: "plain"; size: 32; icon: "text_fields"; tip: "Copy the text in it"; onTapped: root.read() }
                    PanelButton { tone: "plain"; size: 32; icon: "edit"; tip: "Draw on it"; onTapped: { root.shown = false; root.edit(root.path) } }
                    PanelButton { visible: !root.saved; tone: "plain"; size: 32; icon: "save"; tip: "Save it"; onTapped: {
                        const to = BarTools.shotsDir + "/" + Qt.formatDateTime(new Date(), "yyyy-MM-dd HH-mm-ss") + ".png"
                        Quickshell.execDetached(["sh", "-c", "mkdir -p \"$2\" && cp -- \"$1\" \"$3\"", "sh", root.path, BarTools.shotsDir, to]); root.saved = true; leave.restart()
                    } }
                    PanelButton { tone: "plain"; size: 32; icon: "close"; tip: "Close"; onTapped: root.shown = false }
                }
            }
        }
    }
}
