import QtQuick
import QtQuick.Effects

// The picture of a file: its own small picture if it has one, otherwise an icon in the colour of its kind.
Item {
    id: root
    property string path
    property string kind: "file"
    property real time: 0
    property bool link: false
    property bool live: true                    // the small picture is worth loading
    readonly property bool pictured: ["image", "video", "pdf"].includes(kind)
    readonly property var icons: ({ folder: "folder", image: "image", video: "movie", audio: "music_note", pdf: "picture_as_pdf", archive: "folder_zip", text: "description", doc: "article", sheet: "table", slides: "slideshow", code: "code", font: "text_fields", app: "apps", file: "draft" })

    Icon {
        id: ic
        visible: pic.status !== Image.Ready
        anchors.centerIn: parent
        name: root.icons[root.kind] ?? "draft"; size: Math.round(Math.min(root.width, root.height) * (root.kind === "folder" ? 0.92 : 0.72)); fill: 1
        color: root.kind === "folder" ? Look.accent : Look.faint
    }
    Image {
        id: pic
        anchors.fill: parent
        source: root.live && root.pictured && root.path !== "" ? Desk.thumb(root.path, root.time) : ""
        sourceSize: root.width > 200 ? Qt.size(512, 512) : Qt.size(256, 256)
        asynchronous: true; cache: true; fillMode: Image.PreserveAspectFit
        visible: false; smooth: true; mipmap: true
    }
    MultiEffect {
        visible: pic.status === Image.Ready
        x: (parent.width - width) / 2; y: (parent.height - height) / 2
        width: pic.paintedWidth; height: pic.paintedHeight
        source: ShaderEffectSource { sourceItem: pic; hideSource: false; sourceRect: Qt.rect((pic.width - pic.paintedWidth) / 2, (pic.height - pic.paintedHeight) / 2, pic.paintedWidth, pic.paintedHeight) }
        maskEnabled: true; maskThresholdMin: 0.5; maskSpreadAtMin: 1
        maskSource: ShaderEffectSource { sourceItem: Rectangle { width: Math.max(1, pic.paintedWidth); height: Math.max(1, pic.paintedHeight); radius: Math.min(Look.small, width / 5) } }
        Rectangle {
            visible: root.kind === "video"; anchors.centerIn: parent; width: Math.min(30, parent.height * 0.4); height: width; radius: width / 2; color: "#99000000"
            Icon { anchors.centerIn: parent; name: "play_arrow"; size: parent.width * 0.7; fill: 1; color: "white" }
        }
    }
    Rectangle {
        visible: root.link; width: 20; height: 20; radius: 10; color: Look.solid
        x: root.width / 2 + Math.min(root.width, root.height) / 2 - 18; y: root.height - 20
        Icon { anchors.centerIn: parent; name: "link"; size: 14 }
    }
}
