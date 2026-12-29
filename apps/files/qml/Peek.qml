import QtQuick

// A closer look without opening anything (Space): pictures, videos, sound, text, the first page of a PDF, and the facts.
Rectangle {
    id: root
    property var it: ({})
    property bool shown: false
    property real weight: -1
    readonly property var facts: shown && it.path ? Desk.facts(it.path) : ({})
    signal step(int by)
    signal open()
    signal closed()
    anchors.fill: parent; z: 80; color: "#b0000000"
    opacity: shown ? 1 : 0; visible: opacity > 0
    Behavior on opacity { NumberAnimation { duration: Look.ms(130) } }
    function show(what: var): void { it = what; weight = what.isDir ? -1 : what.size; shown = true; if (what.isDir) Desk.weigh(what.path); keys.forceActiveFocus() }
    function close(): void { if (shown) { shown = false; closed() } }
    Connections { target: Desk; function onWeighed(path, bytes) { if (path === root.it.path) root.weight = bytes } }
    MouseArea { anchors.fill: parent; enabled: root.shown; onClicked: root.close(); onWheel: w => w.accepted = true }
    Item {
        id: keys
        Keys.onPressed: e => {
            if (e.key === Qt.Key_Space || e.key === Qt.Key_Escape) root.close(); else if (e.key === Qt.Key_Left || e.key === Qt.Key_Up) root.step(-1); else if (e.key === Qt.Key_Right || e.key === Qt.Key_Down) root.step(1); else if (e.key === Qt.Key_Return) root.open()
            e.accepted = true
        }
    }
    Rectangle {
        id: pane
        anchors.centerIn: parent
        readonly property bool wide: ["image", "video", "pdf", "text", "code"].includes(root.it.kind ?? "")
        width: Math.min(root.width - 60, wide ? 860 : 440); height: Math.min(root.height - 60, wide ? 620 : 380); radius: Look.large; color: Look.solid
        scale: root.shown ? 1 : 0.96
        Behavior on scale { NumberAnimation { duration: Look.ms(170); easing.type: Easing.OutCubic } }
        MouseArea { anchors.fill: parent; onWheel: w => w.accepted = false }
        Item {
            id: stage
            anchors { fill: parent; margins: 14; bottomMargin: 70 }
            clip: true
            Loader {
                anchors.fill: parent; active: root.visible && !!root.it.path
                sourceComponent: ({ image: imageC, video: mediaC, audio: mediaC, text: textC, code: textC })[root.it.kind] ?? thingC
            }
        }
        Component { id: imageC; AnimatedImage { source: Desk.url(root.it.path); fillMode: sourceSize.width > width || sourceSize.height > height ? Image.PreserveAspectFit : Image.Pad; asynchronous: true; cache: false; mipmap: true; onStatusChanged: if (status === Image.Error) source = "" ; Thing { visible: parent.status !== Image.Ready; anchors.fill: parent; path: root.it.path; kind: "image"; time: root.it.time } } }
        Component { id: mediaC; Loader { source: "Player.qml"; onLoaded: { item.path = root.it.path; item.sound = root.it.kind === "audio"; item.running = Qt.binding(() => root.shown) } } }
        Component { id: thingC; Item { Thing { anchors.centerIn: parent; width: root.it.kind === "pdf" ? parent.width : 190; height: root.it.kind === "pdf" ? parent.height : 190; path: root.it.path; kind: root.it.kind; time: root.it.time; link: root.it.isLink } } }
        Component {
            id: textC
            Flickable {
                contentHeight: words.height; clip: true; boundsBehavior: Flickable.StopAtBounds
                TextEdit { id: words; width: parent.width; readOnly: true; activeFocusOnPress: false; textFormat: TextEdit.PlainText; wrapMode: TextEdit.Wrap; color: Look.text; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: Look.px(12.5); text: Desk.head(root.it.path) || "There is nothing to read in this file" }
            }
        }
        Column {
            anchors { left: parent.left; right: buttons.left; bottom: parent.bottom; margins: 18; bottomMargin: 14 }
            Txt { width: parent.width; elide: Text.ElideMiddle; text: root.it.name ?? ""; font.pixelSize: Look.px(15); font.weight: Font.DemiBold }
            Txt {
                width: parent.width; elide: Text.ElideRight; color: Look.subtext; font.pixelSize: Look.px(12)
                text: [root.facts.type, root.facts.dimensions, root.facts.inside !== undefined ? (root.facts.inside === 1 ? "1 thing inside" : root.facts.inside + " things inside") : "", root.weight >= 0 ? Desk.bytes(root.weight) : root.it.isDir ? "adding up…" : "", root.it.time ? Desk.when(root.it.time) : "", root.facts.link ? "link to " + root.facts.link : ""].filter(t => t).join(",  ")
            }
        }
        Row {
            id: buttons
            anchors { right: parent.right; bottom: parent.bottom; margins: 14 } spacing: 6
            Btn { visible: root.it.kind === "image"; icon: "wallpaper"; tip: "Set as wallpaper"; onTapped: Desk.wallpaper(root.it.path) }
            Btn { label: "Open"; main: true; onTapped: root.open() }
            Btn { icon: "close"; onTapped: root.close() }
        }
    }
}
