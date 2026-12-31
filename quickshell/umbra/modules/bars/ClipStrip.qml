import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Widgets

// The latest recordings and replays side by side, the newest first. A click plays one; on it: cut it, copy it, throw it away.
Item {
    id: root
    readonly property var files: plug ? plug.files : listed
    readonly property bool looked: plug ? plug.looked : seen          // before that nobody knows whether there are any
    property var plug: null                                          // the plugin's list, always up to date
    property var listed: []
    property bool seen: false
    signal said(string what)
    signal away()                               // something opens elsewhere
    property int tall: 84
    height: tall + (more ? 13 : 0)
    readonly property bool more: last > first + 2   // than fit

    Component.onCompleted: {
        if (Quickshell.env("UMBRA_WINDOWS") === "1") {
            const c = Qt.createComponent("ClipsPlug.qml")
            if (c.status === Component.Ready) plug = c.createObject(root)
        }
        refresh()
    }
    function refresh(): void { if (plug) plug.refresh(); else if (!lister.running) lister.running = true }
    Process {
        id: lister
        command: ["bash", "-c", "shopt -s nullglob; f=(\"$1\"/*.mp4); (( ${#f[@]} )) || exit 0; ls -t -- \"${f[@]}\" | head -20 | while IFS= read -r p; do t=$(\"$2\" thumb \"$p\" 2>/dev/null) || t=; l=$(ffprobe -v error -show_entries format=duration -of csv=p=0 \"$p\" 2>/dev/null); printf '%s\\t%s\\t%s\\n' \"$p\" \"$t\" \"${l%.*}\"; done",
            "sh", BarTools.recordDir, Quickshell.shellPath("scripts/clip.sh")]
        stdout: StdioCollector { onStreamFinished: { root.seen = true; root.listed = text.split("\n").filter(l => l.length > 0).map(l => { const c = l.split("\t"); return { file: c[0], pic: c[1] ?? "", len: Number(c[2]) || 0 } }) } }
    }
    Process { id: binner; onExited: code => { root.said(code === 0 ? "Moved to the trash" : "It could not be moved"); root.refresh() } }

    function act(what: string, file: string): void {
        if (what === "cut") { root.away(); BarTools.shotTool("clip", file) }
        else if (what === "copy") { Quickshell.execDetached(["sh", "-c", "printf 'file://%s\\r\\n' \"$1\" | wl-copy -t text/uri-list", "sh", encodeURI(file)]); root.said("Copied, paste it anywhere") }
        else if (!binner.running) { binner.command = ["gio", "trash", "--", file]; binner.running = true }
    }

    // One clip a step. The wheel, the arrows and the arrow keys glide to the next one; fingers move it directly and it settles on
    // the nearest when they stop.
    property int edge: 20                       // the panel's margin: the clips run on under it, to both sides
    readonly property real pitch: Math.round(tall * 1.76) + 8
    readonly property real first: -edge
    readonly property real last: Math.max(first, files.length * pitch - 8 + edge - strip.width)
    readonly property real now: glide.running ? glide.to : strip.contentX
    readonly property bool before: now > first + 2
    readonly property bool after: now < last - 2
    function to(x: real): void { glide.stop(); glide.to = Math.max(first, Math.min(last, x)); glide.start() }
    function step(way: int): void { const i = (now - first) / pitch; to(first + (way > 0 ? Math.floor(i + 0.02) + 1 : Math.ceil(i - 0.02) - 1) * pitch) }
    function settle(): void { if (strip.contentX < last - 2) to(first + Math.round((strip.contentX - first) / pitch) * pitch) }
    function home(): void { glide.stop(); strip.contentX = first }
    // from its name, "2026-12-31 12-16-09": today the time, before that the day
    function when(file: string): string {
        const m = file.match(/(\d{4})-(\d\d)-(\d\d)[ _](\d\d)-(\d\d)-\d\d[^/]*$/); if (!m) return ""
        const d = new Date(+m[1], +m[2] - 1, +m[3]), t = new Date(), days = Math.round((new Date(t.getFullYear(), t.getMonth(), t.getDate()) - d) / 86400000)
        return days === 0 ? m[4] + ":" + m[5] : days === 1 ? "Yesterday" : Qt.formatDate(d, "d MMM")
    }

    HoverHandler { id: around }
    ListView {
        id: strip
        x: -root.edge; width: root.width + 2 * root.edge; height: root.tall
        orientation: ListView.Horizontal; spacing: 8; boundsBehavior: Flickable.DragOverBounds; clip: true
        leftMargin: root.edge; rightMargin: root.edge
        flickDeceleration: 2500; cacheBuffer: 500
        model: root.files
        onDraggingChanged: if (dragging) glide.stop()
        onMovementEnded: root.settle()
        NumberAnimation { id: glide; target: strip; property: "contentX"; duration: BarStyle.ms(320); easing.type: Easing.OutCubic }
        Timer { id: rest; interval: 140; onTriggered: root.settle() }
        WheelHandler {
            property real turned: 0
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            onWheel: e => {
                const p = Math.abs(e.pixelDelta.x) > Math.abs(e.pixelDelta.y) ? e.pixelDelta.x : e.pixelDelta.y
                if (p !== 0) { glide.stop(); strip.contentX = Math.max(root.first, Math.min(root.last, strip.contentX - p)); rest.restart(); return }
                const a = Math.abs(e.angleDelta.x) > Math.abs(e.angleDelta.y) ? e.angleDelta.x : e.angleDelta.y
                if (a * turned < 0) turned = 0
                turned += a
                if (Math.abs(turned) >= 120) { root.step(turned < 0 ? 1 : -1); turned = 0 }
            }
        }
        delegate: ClippingRectangle {
            id: clip
            required property var modelData
            // what runs out at a side steps back a little
            readonly property real out: Math.max(0, Math.min(1, Math.max(strip.contentX - x, x + width - strip.contentX - strip.width) / width))
            opacity: 1 - 0.55 * out; scale: 1 - 0.07 * out
            width: Math.round(root.tall * 1.76); height: root.tall
            radius: BarStyle.radiusSmall; color: BarStyle.card
            Image { anchors.fill: parent; source: clip.modelData.pic === "" ? "" : "file://" + clip.modelData.pic; sourceSize.width: 400; fillMode: Image.PreserveAspectCrop; asynchronous: true }
            Rectangle { anchors.fill: parent; color: "black"; opacity: over.hovered ? 0.35 : 0; Behavior on opacity { NumberAnimation { duration: BarStyle.ms(100) } } }
            Rectangle {
                x: 6; y: parent.height - height - 6; width: badge.width + 12; height: 20; radius: 10; color: "#a6000000"
                Row {
                    id: badge
                    anchors.centerIn: parent; spacing: 2
                    BarIcon { anchors.verticalCenter: parent.verticalCenter; name: "play_arrow"; size: 14; fill: 1; color: "white" }
                    BarText { anchors.verticalCenter: parent.verticalCenter; text: BarTools.clock(clip.modelData.len); font.pixelSize: BarStyle.px(11); color: "white" }
                }
            }
            BarText {
                visible: text !== ""; anchors { right: parent.right; bottom: parent.bottom; rightMargin: 12; bottomMargin: 9 }
                text: root.when(clip.modelData.file); font.pixelSize: BarStyle.px(11); color: "white"
                Rectangle { z: -1; anchors.centerIn: parent; width: parent.width + 12; height: 20; radius: 10; color: "#a6000000" }
            }
            HoverHandler { id: over; cursorShape: Qt.PointingHandCursor }
            MouseArea { anchors.fill: parent; onClicked: { root.away(); Quickshell.execDetached(["xdg-open", clip.modelData.file]) } }
            Row {
                visible: over.hovered
                anchors { right: parent.right; top: parent.top; margins: 6 }
                spacing: 4
                Repeater {
                    model: [{ i: "content_cut", w: "cut" }, { i: "content_copy", w: "copy" }, { i: "delete", w: "bin" }]
                    delegate: Rectangle {
                        id: key
                        required property var modelData
                        width: 26; height: 26; radius: BarStyle.radiusSmall
                        color: at.containsMouse ? BarStyle.accent : BarStyle.surface
                        BarIcon { anchors.centerIn: parent; name: key.modelData.i; size: 15; color: at.containsMouse ? BarStyle.inkOnAccent : BarStyle.text }
                        MouseArea { id: at; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.act(key.modelData.w, clip.modelData.file) }
                    }
                }
            }
        }
    }
    Repeater {
        model: [-1, 1]
        delegate: BarButton {
            id: arrow
            required property int modelData
            readonly property bool can: modelData < 0 ? root.before : root.after
            x: modelData < 0 ? -8 : root.width - width + 8; y: (root.tall - height) / 2
            width: 36; height: 36; radius: 18; tone: "filled"
            visible: opacity > 0.01; enabled: can; opacity: can && around.hovered ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: BarStyle.ms(140) } }
            onTapped: root.step(modelData)
            BarIcon { anchors.centerIn: parent; name: arrow.modelData < 0 ? "chevron_left" : "chevron_right"; size: 22; color: BarStyle.inkOnAccent }
        }
    }
    // where in the row this is
    Rectangle {
        visible: root.more
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom }
        width: 72; height: 4; radius: 2; color: BarStyle.track
        Rectangle {
            readonly property real part: root.last - root.first
            width: Math.max(14, parent.width * strip.width / (part + strip.width)); height: 4; radius: 2; color: BarStyle.subtext
            x: (parent.width - width) * Math.max(0, Math.min(1, (strip.contentX - root.first) / Math.max(1, part)))
        }
    }
}
