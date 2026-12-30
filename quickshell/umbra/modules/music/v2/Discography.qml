import QtQuick
import qs.modules.music

// An artist's whole discography, like Spotify's: chips to pick albums, singles and EPs or compilations, newest first,
// in a grid that shows two rows until "Show all" opens the rest.
Item {
    id: root
    property var model: []                     // albums, newest first
    property int artSize: 164
    property string pick: "all"                // all | album | single | compilation
    property bool all: false
    readonly property var counts: {
        const m = root.model ?? []
        const c = { all: m.length, album: 0, single: 0, compilation: 0 }
        for (const a of m) if (c[a?.album_type] !== undefined) c[a.album_type]++
        return c
    }
    readonly property var shown: root.pick === "all" ? (root.model ?? []) : (root.model ?? []).filter(a => a?.album_type === root.pick)
    readonly property int perRow: Math.max(1, Math.floor((width + 20) / (artSize + 20)))
    readonly property int limit: root.all ? shown.length : Math.min(shown.length, perRow * 2)
    readonly property int rows: Math.ceil(limit / perRow)
    visible: (model?.length ?? 0) > 0
    height: visible ? 64 + 48 + rows * (artSize + 52 + 20) + (shown.length > perRow * 2 ? 44 : 0) : 0
    onPickChanged: root.all = false

    OText { y: 0; height: 16; text: "DISCOGRAPHY"; font.pixelSize: 11; font.letterSpacing: 1.2; color: Qt.rgba(1, 1, 1, 0.5) }
    OText { y: 20; height: 28; text: root.counts.all + (root.counts.all === 1 ? " release" : " releases"); font.pixelSize: 20; font.weight: Font.DemiBold }

    Row {
        y: 64; spacing: 8
        Repeater {
            model: [{ v: "all", l: "All" }, { v: "album", l: "Albums" }, { v: "single", l: "Singles and EPs" }, { v: "compilation", l: "Compilations" }]
            delegate: Rectangle {
                id: chip
                required property var modelData
                readonly property bool on: root.pick === modelData.v
                visible: (root.counts[modelData.v] ?? 0) > 0
                width: visible ? chipText.implicitWidth + 28 : 0; height: 32; radius: 16
                color: on ? "#FFFFFF" : (chipH.hovered ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, 0.09))
                Behavior on color { ColorAnimation { duration: 80 } }
                OText { id: chipText; anchors.centerIn: parent; elide: Text.ElideNone; font.pixelSize: 12
                        text: chip.modelData.l + "  " + root.counts[chip.modelData.v]; color: chip.on ? "#000000" : "#FFFFFF" }
                HoverHandler { id: chipH; cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: root.pick = chip.modelData.v }
            }
        }
    }

    Flow {
        id: grid
        y: 64 + 48; width: parent.width; spacing: 20
        Repeater {
            model: root.shown.slice(0, root.limit)
            delegate: Card2 {
                required property var modelData
                item: modelData; kind: "album"; artSize: root.artSize
                sub: (modelData?.release_date ?? "").slice(0, 4) + " · " + (modelData?.album_type === "single" ? ((modelData?.total_tracks ?? 1) > 3 ? "EP" : "Single")
                                                                            : modelData?.album_type === "compilation" ? "Compilation" : "Album")
            }
        }
    }

    Rectangle {
        visible: root.shown.length > root.perRow * 2
        anchors.bottom: parent.bottom; anchors.horizontalCenter: parent.horizontalCenter
        width: moreText.implicitWidth + 32; height: 32; radius: 16
        color: moreH.hovered ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, 0.09)
        OText { id: moreText; anchors.centerIn: parent; elide: Text.ElideNone; font.pixelSize: 12; font.weight: Font.DemiBold
                text: root.all ? "Show less" : "Show all " + root.shown.length }
        HoverHandler { id: moreH; cursorShape: Qt.PointingHandCursor }
        TapHandler { onTapped: root.all = !root.all }
    }
}
