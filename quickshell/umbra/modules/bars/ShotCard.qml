import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import qs
import qs.services

// The shot just taken, in the corner for a few seconds: click it to draw on it, drag it into an app or a chat, save a
// copied one, or leave it alone.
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
        root.path = file; root.saved = kept; root.shown = true; leave.restart()
    }
    function hide(): void { root.shown = false }
    // one that was only copied is a temporary file: it goes when the next one comes
    function drop(): void { if (root.path !== "" && !root.saved) Quickshell.execDetached(["rm", "-f", "--", root.path]); root.path = "" }
    Timer { id: leave; interval: 4500; onTriggered: root.shown = false }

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
            implicitWidth: 300; implicitHeight: 260
            WlrLayershell.layer: WlrLayer.Overlay; WlrLayershell.namespace: "quickshell:umbra-shot-card"
            mask: Region { item: card }
            BackgroundEffect.blurRegion: Region { item: BarStyle.blur ? card : null; radius: BarStyle.radiusLarge }
            GlassPane {
                id: card
                readonly property real ratio: pic.implicitHeight > 0 ? pic.implicitWidth / pic.implicitHeight : 1.6
                readonly property real picH: Math.max(60, Math.min(160, 228 / ratio))
                width: 248; height: picH + 20 + 38; radius: BarStyle.radiusLarge
                x: parent.width - (width + 20) * win.out; y: parent.height - height - 20
                HoverHandler { id: over; onHoveredChanged: if (hovered) leave.stop(); else leave.restart() }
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
                BarText { x: 16; y: card.height - 33; text: root.saved ? "Saved" : "Copied"; font.weight: Font.DemiBold }
                Row {
                    anchors.right: parent.right; anchors.rightMargin: 8; y: card.height - 38; spacing: 0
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
