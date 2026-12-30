import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Widgets

// The latest screenshots and recordings. A click opens one; the pencil draws on a picture, the scissors bring back the
// card of a video.
Column {
    id: root

    readonly property string dir: BarTools.shotsDir
    property var files: []
    spacing: 8

    function refresh(): void { if (!lister.running) lister.running = true }
    onVisibleChanged: if (visible) root.refresh()
    Component.onCompleted: root.refresh()

    Process {
        id: lister
        command: ["bash", "-c", "shopt -s nullglob; f=(\"$1\"/*.png \"$2\"/*.mp4); (( ${#f[@]} )) || exit 0; ls -t -- \"${f[@]}\" | head -6 | while IFS= read -r p; do case $p in *.mp4) t=$(\"$3\" thumb \"$p\" 2>/dev/null) || t=; l=$(ffprobe -v error -show_entries format=duration -of csv=p=0 \"$p\" 2>/dev/null); printf '%s\\t%s\\t%s\\n' \"$p\" \"$t\" \"${l%.*}\";; *) printf '%s\\t%s\\t\\n' \"$p\" \"$p\";; esac; done",
            "sh", root.dir, BarTools.recordDir, Quickshell.shellPath("scripts/clip.sh")]
        stdout: StdioCollector { onStreamFinished: root.files = text.split("\n").filter(l => l.length > 0).map(l => { const c = l.split("\t"); return { file: c[0], pic: c[1] ?? "", len: c[2] ?? "", video: c[0].endsWith(".mp4") } }) }
    }

    Grid {
        columns: 2
        spacing: 8
        Repeater {
            model: root.files
            delegate: ClippingRectangle {
                id: cell
                required property var modelData
                width: Math.floor((root.width - 8) / 2); height: Math.round(width * 0.62)
                radius: BarStyle.radiusSmall
                color: BarStyle.card
                Image {
                    anchors { fill: parent; margins: 6 }
                    source: cell.modelData.pic === "" ? "" : "file://" + cell.modelData.pic
                    // whole, in its own shape, and read at the size it is drawn
                    sourceSize: Qt.size(width, height)
                    fillMode: Image.PreserveAspectFit
                    asynchronous: true
                    cache: false
                }
                Rectangle { anchors.fill: parent; color: "black"; opacity: cellHover.hovered ? 0.25 : 0; Behavior on opacity { NumberAnimation { duration: BarStyle.ms(100) } } }
                Rectangle {
                    visible: cell.modelData.video
                    x: 6; y: parent.height - height - 6; width: badge.width + 12; height: 20; radius: 10; color: "#a6000000"
                    Row {
                        id: badge
                        anchors.centerIn: parent; spacing: 2
                        BarIcon { anchors.verticalCenter: parent.verticalCenter; name: "play_arrow"; size: 14; fill: 1; color: "white" }
                        BarText { anchors.verticalCenter: parent.verticalCenter; text: BarTools.clock(Number(cell.modelData.len) || 0); font.pixelSize: BarStyle.px(11); color: "white" }
                    }
                }
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Quickshell.execDetached(["xdg-open", cell.modelData.file]) }
                Rectangle {
                    visible: cellHover.hovered || editArea.containsMouse
                    x: parent.width - width - 6; y: 6
                    width: 26; height: 26; radius: BarStyle.radiusSmall
                    color: editArea.containsMouse ? BarStyle.accent : BarStyle.surface
                    BarIcon { anchors.centerIn: parent; name: cell.modelData.video ? "content_cut" : "draw"; size: 15; color: editArea.containsMouse ? BarStyle.inkOnAccent : BarStyle.text }
                    MouseArea { id: editArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Quickshell.execDetached(["qs", "ipc", "--pid", String(Quickshell.processId), "call", "screenshot", cell.modelData.video ? "clip" : "edit", cell.modelData.file]) }
                }
                HoverHandler { id: cellHover }
            }
        }
    }
}
