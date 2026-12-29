pragma ComponentBehavior: Bound
import QtQuick
import Qt.labs.folderlistmodel
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import qs.modules.common

// Settings > Profile: your pictures as a grid, then the round cut-out: drag it, zoom with the wheel or the slider. What is
// saved is a small square copy, so the original can move or go.
Rectangle {
    id: root
    signal done()
    readonly property string home: Quickshell.env("HOME")
    readonly property string store: home + "/.local/share/umbra"
    property string folder: home + "/Pictures"
    property string chosen: ""
    property bool failed: false
    readonly property bool atHome: folder === home
    color: BarStyle.surface
    function up(): void { if (!atHome) { const p = folder.replace(/\/[^/]*$/, ""); folder = p.startsWith(home) ? p : home } }
    // a path as an address: spaces, # and % in names stay readable
    function url(p: string): string { return "file://" + p.split("/").map(encodeURIComponent).join("/") }
    focus: true
    Component.onCompleted: { forceActiveFocus(); mk.running = true }
    Process { id: mk; command: ["mkdir", "-p", root.store] }
    Keys.onPressed: event => {
        if (event.key === Qt.Key_Escape) { if (chosen !== "") chosen = ""; else done() }
        else if (event.key === Qt.Key_Backspace) { if (chosen !== "") chosen = ""; else up() }
        else if (chosen !== "" && (event.key === Qt.Key_Return || event.key === Qt.Key_Enter)) cut.save()
        else if (chosen !== "" && (event.key === Qt.Key_Plus || event.key === Qt.Key_Equal)) cut.zoomTo(cut.zoom + 0.1)
        else if (chosen !== "" && event.key === Qt.Key_Minus) cut.zoomTo(cut.zoom - 0.1)
        else if (chosen === "" && event.key === Qt.Key_Right) grid.moveCurrentIndexRight()
        else if (chosen === "" && event.key === Qt.Key_Left) grid.moveCurrentIndexLeft()
        else if (chosen === "" && event.key === Qt.Key_Down) grid.moveCurrentIndexDown()
        else if (chosen === "" && event.key === Qt.Key_Up) grid.moveCurrentIndexUp()
        else if (chosen === "" && (event.key === Qt.Key_Return || event.key === Qt.Key_Enter)) { if (grid.currentIndex >= 0) root.take(grid.currentIndex) }
        event.accepted = true
    }
    function take(i: int): void {
        const p = files.get(i, "filePath")
        if (!p) return
        if (files.isFolder(i)) { folder = p; grid.currentIndex = -1 } else { failed = false; chosen = p; cut.zoom = 1 }
    }
    MouseArea { anchors.fill: parent; onWheel: w => w.accepted = true }

    FolderListModel {
        id: files
        folder: root.url(root.folder)
        nameFilters: ["*.png", "*.jpg", "*.jpeg", "*.webp", "*.avif", "*.gif", "*.bmp"]
        caseSensitive: false; showDirsFirst: true; showHidden: false; sortField: FolderListModel.Time
    }

    // ---- top: back, where you are, close
    PanelButton { id: back; x: 24; y: 18; tone: "tonal"; size: 40; radius: 20; iconSize: 22; icon: "arrow_back"; onTapped: { if (root.chosen !== "") root.chosen = ""; else if (root.atHome) root.done(); else root.up() } }
    BarText { x: 78; y: 16; width: parent.width - 150; elide: Text.ElideRight; text: root.chosen !== "" ? "Choose the part to show" : "Choose a picture"; font.family: BarStyle.displayFont; font.pixelSize: BarStyle.px(20); font.weight: Font.Bold }
    BarText { x: 78; y: 42; width: parent.width - 150; elide: Text.ElideMiddle; color: BarStyle.subtext; text: root.chosen !== "" ? root.chosen.split("/").pop() : root.atHome ? "Home" : root.folder.slice(root.home.length + 1).split("/").join("  ›  ") }
    PanelButton { anchors { right: parent.right; rightMargin: 24 } y: 18; tone: "plain"; size: 40; radius: 20; iconSize: 22; icon: "close"; onTapped: root.done() }

    // ---- the grid
    GridView {
        id: grid
        visible: root.chosen === ""
        x: 20; y: 76; width: parent.width - 40; height: parent.height - y - 12
        readonly property int across: Math.max(2, Math.floor(width / 150))
        cellWidth: Math.floor(width / across); cellHeight: cellWidth
        clip: true; boundsBehavior: Flickable.StopAtBounds
        model: files; currentIndex: -1; cacheBuffer: 300
        delegate: Item {
            id: cell
            required property string filePath
            required property string fileName
            required property bool fileIsDir
            required property int index
            width: grid.cellWidth; height: grid.cellHeight
            ClippingRectangle {
                anchors { fill: parent; margins: 5 } radius: BarStyle.radiusMedium; color: over.hovered ? BarStyle.cardHigh : BarStyle.card
                Image { id: pic; anchors.fill: parent; visible: !cell.fileIsDir; source: cell.fileIsDir ? "" : root.url(cell.filePath); asynchronous: true; cache: false; fillMode: Image.PreserveAspectCrop; sourceSize.width: 260; autoTransform: true
                    opacity: status === Image.Ready ? 1 : 0; Behavior on opacity { NumberAnimation { duration: BarStyle.motionFast } } }
                Column { visible: cell.fileIsDir || pic.status === Image.Error; anchors.centerIn: parent; width: parent.width - 16; spacing: 6
                    BarIcon { anchors.horizontalCenter: parent.horizontalCenter; name: cell.fileIsDir ? "folder" : "broken_image"; size: 38; fill: 1; color: cell.fileIsDir ? BarStyle.accent : BarStyle.faint }
                    BarText { width: parent.width; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight; text: cell.fileName } }
            }
            Rectangle { visible: over.hovered || grid.currentIndex === cell.index; anchors { fill: parent; margins: 5 } radius: BarStyle.radiusMedium; color: "transparent"; border.width: 2; border.color: BarStyle.accent }
            HoverHandler { id: over; cursorShape: Qt.PointingHandCursor }
            TapHandler { onTapped: { if (cell.fileIsDir || pic.status !== Image.Error) root.take(cell.index) } }
        }
    }
    Column { visible: root.chosen === "" && files.status === FolderListModel.Ready && files.count === 0; anchors.centerIn: parent; spacing: 14
        Eclipse { anchors.horizontalCenter: parent.horizontalCenter }
        BarText { anchors.horizontalCenter: parent.horizontalCenter; text: "No pictures in this folder"; color: BarStyle.subtext } }

    // ---- the cut-out
    Item {
        id: cut
        visible: root.chosen !== ""
        x: 0; y: 76; width: parent.width; height: parent.height - y
        readonly property real side: Math.min(340, height - 130)
        property real zoom: 1
        readonly property real fit: big.implicitWidth > 0 ? side / Math.min(big.implicitWidth, big.implicitHeight) : 1
        function hold(): void { big.x = Math.min(0, Math.max(side - big.width, big.x)); big.y = Math.min(0, Math.max(side - big.height, big.y)) }
        function middle(): void { big.x = (side - big.width) / 2; big.y = (side - big.height) / 2 }
        // the middle of the circle stays where it is
        function zoomTo(z: real): void {
            const to = Math.max(1, Math.min(5, z)), k = to / zoom, cx = side / 2 - big.x, cy = side / 2 - big.y
            zoom = to; big.x = side / 2 - cx * k; big.y = side / 2 - cy * k; hold()
        }
        function save(): void {
            if (big.status !== Image.Ready) return
            const old = String(Config.options?.account?.avatar ?? ""), to = root.store + "/face-" + Date.now() + ".png"
            const went = frame.grabToImage(r => {
                if (!r.saveToFile(to)) { root.failed = true; return }
                Config.setNestedValue("account.avatar", to)
                // only a copy this made itself
                if (/^face-\d+\.png$/.test(old.slice(root.store.length + 1)) && old.startsWith(root.store + "/")) Quickshell.execDetached(["rm", "-f", "--", old])
                root.done()
            }, Qt.size(512, 512))
            if (!went) root.failed = true
        }
        Item {
            id: hole
            width: cut.side; height: width; anchors.horizontalCenter: parent.horizontalCenter
            Item {
                id: frame
                anchors.fill: parent; clip: true
                Image {
                    id: big
                    source: root.chosen === "" ? "" : root.url(root.chosen)
                    asynchronous: true; cache: false; autoTransform: true; mipmap: true
                    sourceSize: Qt.size(1600, 1600); fillMode: Image.PreserveAspectFit
                    width: implicitWidth * cut.fit * cut.zoom; height: implicitHeight * cut.fit * cut.zoom
                    onStatusChanged: { if (status === Image.Ready) Qt.callLater(cut.middle); else if (status === Image.Error) root.failed = true }
                }
            }
            // what falls outside the circle is dimmed
            Canvas {
                anchors.fill: parent
                onPaint: { const c = getContext("2d"); c.reset(); c.fillStyle = Qt.rgba(0, 0, 0, 0.62); c.fillRect(0, 0, width, height); c.globalCompositeOperation = "destination-out"; c.beginPath(); c.arc(width / 2, height / 2, width / 2 - 1, 0, Math.PI * 2); c.fill() }
            }
            Rectangle { anchors.fill: parent; radius: width / 2; color: "transparent"; border.width: 3; border.color: BarStyle.accent }
            MouseArea {
                anchors.fill: parent; cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                property point from: Qt.point(0, 0)
                onPressed: m => from = Qt.point(m.x - big.x, m.y - big.y)
                onPositionChanged: m => { big.x = m.x - from.x; big.y = m.y - from.y; cut.hold() }
                onWheel: w => cut.zoomTo(cut.zoom * (w.angleDelta.y > 0 ? 1.12 : 1 / 1.12))
            }
            PinchHandler { target: null; onScaleChanged: d => cut.zoomTo(cut.zoom * d) }
        }
        Row {
            anchors.horizontalCenter: parent.horizontalCenter; y: cut.side + 22; spacing: 12
            BarIcon { anchors.verticalCenter: parent.verticalCenter; name: "zoom_out"; size: 20; color: BarStyle.subtext }
            Item {
                width: 220; height: 32
                Rectangle { anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: 6; radius: 3; color: BarStyle.cardHigh; Rectangle { width: knob.x + 9; height: 6; radius: 3; color: BarStyle.accent } }
                Rectangle { id: knob; anchors.verticalCenter: parent.verticalCenter; x: (cut.zoom - 1) / 4 * (parent.width - width); width: 18; height: 18; radius: 9; color: "#ffffff" }
                MouseArea { anchors.fill: parent; preventStealing: true; function put(m: var): void { cut.zoomTo(1 + 4 * Math.max(0, Math.min(1, m.x / width))) } onPressed: m => put(m); onPositionChanged: m => put(m) }
            }
            BarIcon { anchors.verticalCenter: parent.verticalCenter; name: "zoom_in"; size: 20; color: BarStyle.subtext }
        }
        BarText { visible: root.failed; anchors.horizontalCenter: parent.horizontalCenter; y: cut.side + 56; text: "This picture could not be used. Try another one."; color: BarStyle.danger }
        BarButton { id: use; anchors.horizontalCenter: parent.horizontalCenter; y: cut.side + 76; tone: "filled"; width: 180; height: 44; radius: 22; enabled: !root.failed; opacity: enabled ? 1 : 0.4; onTapped: cut.save()
            BarText { anchors.centerIn: parent; text: "Use this picture"; font.weight: Font.DemiBold; color: use.ink } }
    }
}
