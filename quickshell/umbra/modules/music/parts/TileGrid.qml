import QtQuick
import qs.modules.music

// Tiles in as many columns as fit, under a title. `big`: covers with the name under them, instead of lines.
// `line`: big covers in one line, the arrows at its end show the ones that do not fit.
Column {
    id: root
    property string title: ""
    property var model: []
    property string kind: "playlist"            // or "mixed": each entry says its own { kind, item }
    property bool big: false
    property bool line: false
    property int rows: 0                        // 0: all of them
    property var sub: null                      // item -> its second line
    readonly property int columns: big || line ? Math.max(2, Math.floor((width + 24) / 200)) : Math.max(1, Math.min(4, Math.floor((width + 24) / 324)))
    readonly property real cell: Math.floor((width + 24) / columns) - 24
    readonly property var shown: root.rows > 0 ? (root.model ?? []).slice(0, root.rows * root.columns) : root.model
    visible: (model?.length ?? 0) > 0
    spacing: 12
    Item {
        visible: root.title !== ""; width: root.width; height: 28
        Label { height: 28; size: 20; text: root.title }
        Row {
            visible: root.line && row.contentWidth > row.width + 1
            anchors { right: parent.right; verticalCenter: parent.verticalCenter } spacing: 4
            IconButton { icon: "chevron_left"; size: 22; tip: "Back"; enabledish: !row.atXBeginning; onTapped: row.turn(-1) }
            IconButton { icon: "chevron_right"; size: 22; tip: "More"; enabledish: !row.atXEnd; onTapped: row.turn(1) }
        }
    }
    ListView {
        id: row
        visible: root.line; width: root.width; height: root.cell + 58
        orientation: ListView.Horizontal; spacing: 24; clip: true; boundsBehavior: Flickable.StopAtBounds; cacheBuffer: 400
        model: root.line ? root.model : []
        // a whole page of covers at a time
        function turn(way: int): void { slide.stop(); slide.to = Math.max(0, Math.min(contentWidth - width, Math.round(contentX / (root.cell + 24) + way * root.columns) * (root.cell + 24))); slide.start() }
        onWidthChanged: { slide.stop(); contentX = 0 }
        NumberAnimation { id: slide; target: row; property: "contentX"; duration: 240; easing.type: Easing.OutCubic }
        delegate: CoverTile { required property var modelData; width: root.cell; item: root.kind === "mixed" ? modelData.item : modelData; kind: root.kind === "mixed" ? modelData.kind : root.kind; sub: root.sub ? root.sub(item) : kind === "liked" ? "Playlist" : "" }
    }
    Grid {
        visible: !root.line
        width: root.width; columns: root.columns; columnSpacing: 24; rowSpacing: root.big ? 20 : 8
        Repeater {
            model: root.big || root.line ? [] : root.shown
            delegate: Tile {
                required property var modelData
                width: root.cell
                item: root.kind === "mixed" ? modelData.item : modelData
                kind: root.kind === "mixed" ? modelData.kind : root.kind
                sub: root.sub ? root.sub(item) : ""
            }
        }
        Repeater {
            model: root.big && !root.line ? root.shown : []
            delegate: CoverTile { required property var modelData; width: root.cell; item: modelData; kind: root.kind; sub: root.sub ? root.sub(item) : "" }
        }
    }
}
