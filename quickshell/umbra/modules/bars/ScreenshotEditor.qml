pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io

// The editor window: a finished picture to mark up. The window takes the picture's shape, a small picture is shown larger,
// and its own colours, blurred, fill the room around it. Tools float above, colours and saving below. Used for window shots and for the recent-shots pencil; region and
// screen shots are edited right on the capture overlay instead. `ipc call screenshot edit <png>`.
Scope {
    id: root

    property bool open: false
    property string source: ""
    readonly property string runtime: Quickshell.env("XDG_RUNTIME_DIR") || "/tmp"
    readonly property string shotsDir: BarTools.shotsDir

    function edit(path: string): void {
        if (path.length === 0) return
        Quickshell.execDetached(["mkdir", "-p", root.shotsDir])
        root.source = path
        root.open = true
    }
    function failed(what: string): void { Quickshell.execDetached(["notify-send", "-a", "Screenshot", "-u", "critical", "Screenshot failed", "It could not be " + what]) }
    function dismiss(): void {
        // A temporary shot goes away with the editor; saved files stay.
        if (root.source.startsWith(root.runtime)) Quickshell.execDetached(["rm", "-f", root.source])
        root.open = false
    }

    LazyLoader {
        active: root.open
        component: FloatingWindow {
            id: win
            title: "umbra-screenshot"
            // as large as the picture needs, within what fits the screen and the tools
            readonly property int edge: 40
            readonly property int bars: 76
            readonly property real grown: Math.max(1, Math.min(4, 860 / iw, 420 / ih))
            implicitWidth: Math.round(Math.max(980, Math.min(1440, iw * grown + 2 * edge)))
            implicitHeight: Math.round(Math.max(400, Math.min(860, ih * grown + 2 * bars + 2 * edge)))
            color: BarStyle.surface
            visible: base.status !== Image.Loading
            onVisibleChanged: if (!visible && root.open) root.dismiss()

            property string fname: Qt.formatDateTime(new Date(), "yyyy-MM-dd HH-mm-ss") + ".png"
            readonly property real iw: base.status === Image.Ready ? base.sourceSize.width : 1
            readonly property real ih: base.status === Image.Ready ? base.sourceSize.height : 1
            readonly property real cw: marks.crop.width > 0 ? marks.crop.width : iw
            readonly property real ch: marks.crop.height > 0 ? marks.crop.height : ih

            // ---- Output
            function stamp(): string { return Qt.formatDateTime(new Date(), "yyyy-MM-dd HH-mm-ss") }
            function exportTo(path: string, done: var): void {
                marks.cropDraft = null
                content.grabToImage(r => done(r.saveToFile(path)), Qt.size(Math.round(win.cw), Math.round(win.ch)))
            }
            function doCopy(): void {
                const tmp = root.runtime + "/umbra-shot-copy.png"
                win.exportTo(tmp, ok => {
                    if (!ok) { root.failed("copied"); return }
                    Quickshell.execDetached(["sh", "-c", "wl-copy -t image/png < \"$1\" && notify-send -a Screenshot -i \"$1\" 'Screenshot copied' 'Paste it anywhere'; rm -f \"$1\"", "sh", tmp])
                    root.dismiss()
                })
            }
            function doSave(path: string): void {
                win.exportTo(path, ok => {
                    if (!ok) { root.failed("saved to " + path); return }
                    Quickshell.execDetached(["notify-send", "-a", "Screenshot", "-i", path, "Screenshot saved", path.replace(Quickshell.env("HOME"), "~")])
                    root.dismiss()
                })
            }
            function saveDefault(): void {
                let n = win.fname.trim().replace(/[\/]/g, "-")
                if (n.length === 0) n = win.stamp()
                win.doSave(root.shotsDir + "/" + (n.toLowerCase().endsWith(".png") ? n : n + ".png"))
            }
            Process {
                id: picker
                stdout: StdioCollector { onStreamFinished: { const p = text.trim(); if (p.length > 0) win.doSave(p.endsWith(".png") ? p : p + ".png") } }
            }
            function saveAs(): void {
                picker.command = ["zenity", "--file-selection", "--save", "--confirm-overwrite", "--filename=" + root.shotsDir + "/" + win.stamp() + ".png"]
                picker.running = true
            }

            // ---- Keys
            Item {
                id: keys
                anchors.fill: parent
                focus: !marks.typing
                Component.onCompleted: forceActiveFocus()
                Keys.onPressed: event => {
                    const ctrl = event.modifiers & Qt.ControlModifier, shift = event.modifiers & Qt.ShiftModifier
                    if (event.key === Qt.Key_Escape) root.dismiss()
                    else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) win.doCopy()
                    else if (ctrl && event.key === Qt.Key_Z) marks.undo()
                    else if (ctrl && event.key === Qt.Key_Y) marks.redo()
                    else if (ctrl && shift && event.key === Qt.Key_S) win.saveAs()
                    else if (ctrl && event.key === Qt.Key_S) win.saveDefault()
                    else if (ctrl && event.key === Qt.Key_C) win.doCopy()
                    else if (event.key === Qt.Key_B) marks.tool = "brush"
                    else if (event.key === Qt.Key_I) marks.tool = "line"
                    else if (event.key === Qt.Key_Z) marks.tool = "arrow"
                    else if (event.key === Qt.Key_R) marks.tool = "rect"
                    else if (event.key === Qt.Key_E) marks.tool = "ellipse"
                    else if (event.key === Qt.Key_T) marks.tool = "text"
                    else if (event.key === Qt.Key_M) marks.tool = "marker"
                    else if (event.key === Qt.Key_U) marks.tool = "blur"
                    else if (event.key === Qt.Key_G) marks.tool = "highlight"
                    else if (event.key === Qt.Key_C) marks.tool = "crop"
                    else return
                    event.accepted = true
                }
            }

            // ---- Behind it: the picture itself, far out of focus
            Image {
                anchors.fill: parent; source: base.source; sourceSize.width: 320; fillMode: Image.PreserveAspectCrop; asynchronous: true
                layer.enabled: true
                layer.effect: MultiEffect { blurEnabled: true; blur: 1; blurMax: 64; blurMultiplier: 1.5; autoPaddingEnabled: false; saturation: 0.1; brightness: -0.05 }
            }
            Rectangle { anchors.fill: parent; color: BarStyle.surface; opacity: 0.42 }

            // ---- The picture
            Item {
                id: stage
                y: win.bars
                width: parent.width; height: parent.height - 2 * win.bars

                RectangularShadow {
                    x: fitter.x; y: fitter.y + 10; width: fitter.width * fitter.fit; height: fitter.height * fitter.fit
                    blur: 48; spread: 2; color: Qt.rgba(0, 0, 0, 0.55)
                }
                Item {
                    id: fitter
                    readonly property real fit: Math.min((stage.width - 2 * win.edge) / win.cw, stage.height / win.ch, 4)
                    width: win.cw; height: win.ch
                    scale: fit
                    transformOrigin: Item.TopLeft
                    x: Math.round((stage.width - width * fit) / 2)
                    y: Math.round((stage.height - height * fit) / 2)

                    // Exported as it stands: the cropped area at the original size.
                    Item {
                        id: content
                        anchors.fill: parent
                        clip: true

                        Item {
                            id: world
                            x: -marks.crop.x; y: -marks.crop.y
                            width: win.iw; height: win.ih
                            Image { id: base; anchors.fill: parent; source: root.source.length > 0 ? "file://" + root.source : ""; cache: false; smooth: true }
                            AnnotationLayer {
                                id: marks
                                anchors.fill: parent
                                imageSource: base.source
                                engaged: true
                                viewScale: fitter.fit
                                onTextFinished: keys.forceActiveFocus()
                            }
                        }
                    }
                }
            }

            // a fine line around it, so a dark picture has an edge
            Rectangle { x: fitter.x - 1; y: stage.y + fitter.y - 1; width: fitter.width * fitter.fit + 2; height: fitter.height * fitter.fit + 2; color: "transparent"; border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.14) }

            component Bar: Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                height: 52; radius: 26
                color: Qt.alpha(BarStyle.surface, 0.86)
                border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.1)
            }

            // ---- Above: the tools
            Bar {
                y: 14; width: tools.width + 16
                AnnotationTools { id: tools; anchors.centerIn: parent; ann: marks; withCrop: true }
            }

            // ---- Below: how it draws on the left, where it goes on the right
            Bar {
                y: parent.height - height - 14; width: parent.width - 28
                Row {
                    x: 14; anchors.verticalCenter: parent.verticalCenter; spacing: 10
                    visible: marks.tool !== "crop"
                    AnnotationStyle { ann: marks }
                }
                Row {
                    x: 20; anchors.verticalCenter: parent.verticalCenter; spacing: 8
                    visible: marks.tool === "crop"
                    readonly property bool ready: marks.cropDraft !== null && marks.cropDraft.w > 8 && marks.cropDraft.h > 8
                    BarText { anchors.verticalCenter: parent.verticalCenter; text: parent.ready ? Math.round(marks.cropDraft.w) + " × " + Math.round(marks.cropDraft.h) : "Drag over the part to keep"; color: BarStyle.subtext }
                    EditorChip { visible: parent.ready; icon: "check"; label: "Crop"; primary: true; onTapped: { const d = marks.cropDraft; marks.applyCrop(Qt.rect(Math.round(d.x), Math.round(d.y), Math.round(d.w), Math.round(d.h))) } }
                    EditorChip { visible: marks.cropDraft !== null; label: "Cancel"; onTapped: marks.cropDraft = null }
                }

                Row {
                    anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                    spacing: 8
                    Item {
                        width: 226; height: 36
                        Rectangle { anchors.fill: parent; radius: 18; color: Qt.rgba(1, 1, 1, nameIn.activeFocus ? 0.12 : nameHover.hovered ? 0.08 : 0); border.width: nameIn.activeFocus ? 1 : 0; border.color: BarStyle.accent }
                        TextInput {
                            id: nameIn
                            x: 14; width: parent.width - 28; height: parent.height
                            verticalAlignment: TextInput.AlignVCenter; horizontalAlignment: activeFocus ? TextInput.AlignLeft : TextInput.AlignRight
                            color: activeFocus || nameHover.hovered ? BarStyle.text : BarStyle.subtext
                            font.family: BarStyle.displayFont; font.pixelSize: BarStyle.px(13)
                            clip: true; selectByMouse: true
                            text: win.fname
                            onTextEdited: win.fname = text
                            onAccepted: win.saveDefault()
                            Keys.onEscapePressed: keys.forceActiveFocus()
                        }
                        BarTip { text: "Name, saved in " + root.shotsDir.replace(Quickshell.env("HOME"), "~") + "  (" + Math.round(win.cw) + " × " + Math.round(win.ch) + ")"; external: nameHover.hovered && !nameIn.activeFocus }
                        HoverHandler { id: nameHover }
                    }
                    ShotButton { icon: "folder_open"; tip: "Save somewhere else  (Ctrl+Shift+S)"; onTapped: win.saveAs() }
                    EditorChip { size: 36; iconSize: 18; icon: "save"; label: "Save"; onTapped: win.saveDefault() }
                    EditorChip { size: 36; iconSize: 18; icon: "content_copy"; label: "Copy"; primary: true; onTapped: win.doCopy() }
                }
            }
        }
    }
}
