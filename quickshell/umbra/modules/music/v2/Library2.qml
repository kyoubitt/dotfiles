import QtQuick
import Quickshell.Widgets
import qs.modules.music.orbit
import qs.modules.music

// The left column, like Spotify's: where to go, then Your Library (filters, search, your playlists / albums / artists).
// It shrinks to a strip of covers. Right-click an entry to pin it. Everything sits on the 4 px grid.
Item {
    id: root
    readonly property bool wide: MusicStore.libShown
    width: wide ? 300 : 72
    Behavior on width { NumberAnimation { duration: 120 } }
    readonly property real dpr: Screen.devicePixelRatio

    component Glass: Rectangle {
        radius: MusicStore.glass ? 20 : 8
        color: MusicStore.glass ? Qt.rgba(1, 1, 1, 0.06) : "#121212"
        border.width: MusicStore.glass ? 1 : 0; border.color: Qt.rgba(1, 1, 1, 0.16)
    }

    // ---- where to go
    Glass {
        id: nav
        width: parent.width; height: navCol.implicitHeight + 16
        Column {
            id: navCol
            x: 8; y: 8; width: parent.width - 16
            Repeater {
                model: [{ id: "liked", t: "Liked Songs", i: "favorite" }, { id: "stats", t: "Stats", i: "bar_chart" }]      // Home and Search are in the top bar
                delegate: Item {
                    id: ni
                    required property var modelData
                    readonly property bool on: MusicStore.page === modelData.id
                    width: navCol.width; height: 48
                    Rectangle { anchors.fill: parent; radius: 8; color: ni.on ? Qt.rgba(1, 1, 1, 0.12) : (nh.hovered ? Qt.rgba(1, 1, 1, 0.06) : "transparent")
                        Behavior on color { ColorAnimation { duration: 80 } } }
                    OrbitIcon { x: root.wide ? 12 : Math.round((parent.width - 24) / 8) * 4; anchors.verticalCenter: parent.verticalCenter; name: ni.modelData.i; fill: ni.on ? 1 : 0; size: 24; color: ni.on ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.62) }
                    OText { visible: root.wide; x: 52; width: parent.width - 60; height: 48; text: ni.modelData.t; font.pixelSize: 14; font.weight: ni.on ? Font.DemiBold : Font.Medium; color: ni.on ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.66) }
                    HoverHandler { id: nh }
                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: MusicStore.go(ni.modelData.id, null) }
                    DropArea { id: ndrop; anchors.fill: parent; enabled: ni.modelData.id === "liked" && MusicStore.dragging; keys: ["orbit-tracks"]
                        onDropped: MusicStore.likeTracks(MusicStore.dragTracks) }
                    Rectangle { anchors.fill: parent; radius: 8; color: "transparent"; border.width: 2; border.color: "#1ED760"; visible: ndrop.containsDrag }
                }
            }
        }
    }

    // ---- your library
    Glass {
        id: lib
        y: nav.height + 8; width: parent.width; height: parent.height - y
        clip: true

        Item {
            id: head
            width: parent.width; height: 56
            OrbitIcon { x: root.wide ? 16 : Math.round((parent.width - 24) / 8) * 4; anchors.verticalCenter: parent.verticalCenter; name: "library_music"; size: 24; color: Qt.rgba(1, 1, 1, 0.7) }
            OText { visible: root.wide; x: 52; width: 140; height: 56; text: "Your Library"; font.pixelSize: 14; font.weight: Font.DemiBold; color: Qt.rgba(1, 1, 1, 0.8) }
            Row {
                visible: root.wide
                anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                Item { width: 40; height: 40
                    Rectangle { anchors.fill: parent; radius: 20; color: ah.hovered ? Qt.rgba(1, 1, 1, 0.12) : "transparent" }
                    OrbitIcon { anchors.centerIn: parent; name: "add"; size: 24; color: "#FFFFFF" }
                    HoverHandler { id: ah; onHoveredChanged: hovered ? MusicStore.showTip(ah, "Create a playlist") : MusicStore.hideTip(ah) }
                    // a new playlist, named like Spotify's ("My Playlist #3"), opened with its details sheet so it can be named
                    // and given a cover right away. One at a time: a click while the first is being made does nothing.
                    property bool busy: false
                    opacity: busy ? 0.5 : 1
                    TapHandler { onTapped: {
                        const btn = parent; if (btn.busy) return; btn.busy = true
                        const mine = MusicStore.lists.filter(l => l?.owner?.id === MusicStore.me?.id).length
                        const name = "My Playlist #" + (mine + 1)
                        MusicApi.newPlaylist(name, p => {
                            btn.busy = false
                            if (!p) { MusicStore.tell("Couldn't make a playlist (Spotify said no)"); return }
                            MusicStore.lists = [p].concat(MusicStore.lists)        // shows at once, before the library reloads
                            MusicStore.load(); MusicStore.go("playlist", p); MusicStore.editList = p
                        }) } } }
                Item { width: 40; height: 40
                    Rectangle { anchors.fill: parent; radius: 20; color: ch.hovered ? Qt.rgba(1, 1, 1, 0.12) : "transparent" }
                    OrbitIcon { anchors.centerIn: parent; name: "keyboard_double_arrow_left"; size: 22; color: "#FFFFFF" }
                    HoverHandler { id: ch; onHoveredChanged: hovered ? MusicStore.showTip(ch, "Collapse Your Library") : MusicStore.hideTip(ch) }
                    TapHandler { onTapped: MusicStore.libOpen = false } }
            }
            // collapsed: this opens it again
            TapHandler { enabled: !root.wide; onTapped: MusicStore.libOpen = true }
        }

        Row {
            id: chips
            visible: root.wide
            x: 16; y: head.height; height: 32; spacing: 8
            Repeater {
                model: [{ v: "playlists", l: "Playlists" }, { v: "albums", l: "Albums" }, { v: "artists", l: "Artists" }]
                delegate: Rectangle {
                    id: chip
                    required property var modelData
                    readonly property bool on: MusicStore.libChip === modelData.v
                    width: chipText.implicitWidth + 24; height: 32; radius: 16
                    color: on ? "#FFFFFF" : (chipH.hovered ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, 0.09))
                    Behavior on color { ColorAnimation { duration: 80 } }
                    OText { id: chipText; anchors.centerIn: parent; text: chip.modelData.l; font.pixelSize: 12; elide: Text.ElideNone; color: chip.on ? "#000000" : "#FFFFFF" }
                    HoverHandler { id: chipH; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: MusicStore.libChip = chip.on ? "all" : chip.modelData.v }
                }
            }
        }
        Rectangle {
            id: find
            visible: root.wide
            x: 16; y: head.height + 40; width: parent.width - 32; height: 36; radius: 18
            color: Qt.rgba(1, 1, 1, 0.07); border.width: 1; border.color: fq.activeFocus ? Qt.rgba(1, 1, 1, 0.5) : Qt.rgba(1, 1, 1, 0.14)
            OrbitIcon { x: 12; anchors.verticalCenter: parent.verticalCenter; name: "search"; size: 20; color: Qt.rgba(1, 1, 1, 0.6) }
            TextInput {
                id: fq
                x: 40; width: parent.width - 52; anchors.verticalCenter: parent.verticalCenter
                color: "#F2F2F2"; font.family: "Inter"; font.hintingPreference: Font.PreferNoHinting; font.pixelSize: 13; clip: true; selectByMouse: true
                text: MusicStore.libQuery
                onTextChanged: MusicStore.libQuery = text
            }
            OText { x: 40; height: 36; visible: fq.text.length === 0; text: "Search in your library"; font.pixelSize: 13; color: Qt.rgba(1, 1, 1, 0.45) }
        }

        ListView {
            id: list
            y: root.wide ? head.height + 84 : head.height; width: parent.width; height: parent.height - y
            clip: true; boundsBehavior: Flickable.StopAtBounds; cacheBuffer: 400; bottomMargin: 16
            model: MusicStore.libraryItems
            delegate: Item {
                id: row
                required property var modelData
                readonly property bool playing: (modelData.item.uri ?? "") !== "" && (MusicStore.ctx?.uri === modelData.item.uri || MusicStore.fromUri === modelData.item.uri)
                readonly property bool here: MusicStore.page === modelData.kind && (MusicStore.arg?.id ?? "") === modelData.item.id
                readonly property bool artist: modelData.kind === "artist"
                width: list.width; height: 64
                Rectangle { x: 8; width: parent.width - 16; height: 56; y: 4; radius: 8; color: row.here ? Qt.rgba(1, 1, 1, 0.12) : (rh.hovered ? Qt.rgba(1, 1, 1, 0.07) : "transparent")
                    Behavior on color { ColorAnimation { duration: 80 } } }
                ClippingRectangle {
                    x: root.wide ? 12 : 12; y: 8; width: 48; height: 48; radius: row.artist ? 24 : 8; color: Qt.rgba(1, 1, 1, 0.08)
                    Image {
                        anchors.fill: parent; source: CoverCache.src(MusicStore.artOf(row.modelData.item, true))
                        sourceSize: Qt.size(Math.ceil(48 * root.dpr), Math.ceil(48 * root.dpr)); fillMode: Image.PreserveAspectCrop; asynchronous: true; smooth: true; mipmap: true; cache: true
                    }
                }
                Column {
                    visible: root.wide
                    x: 72; y: 12; width: parent.width - 72 - (row.playing ? 44 : 16); spacing: 0
                    OText { width: parent.width; height: 20; text: row.modelData.item.name; font.pixelSize: 14; font.weight: Font.Medium; color: row.playing ? "#1ED760" : "#FFFFFF" }
                    OText { width: parent.width; height: 16; text: row.modelData.sub; font.pixelSize: 12; font.weight: Font.Normal; color: Qt.rgba(1, 1, 1, 0.5) }
                }
                OrbitIcon { visible: root.wide && row.playing; anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter } name: "volume_up"; fill: 1; size: 18; color: "#1ED760" }
                OrbitIcon { visible: root.wide && MusicStore.isPinned(row.modelData.item.id) && !row.playing; anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter } name: "keep"; size: 16; color: Qt.rgba(1, 1, 1, 0.5) }
                HoverHandler { id: rh; cursorShape: Qt.PointingHandCursor; onHoveredChanged: hovered ? warmT.restart() : warmT.stop() }
                // resting on a playlist asks for its songs ahead, so the click opens it filled in
                Timer { id: warmT; interval: 180; onTriggered: if (row.modelData.kind === "playlist" || row.modelData.kind === "album") MusicApi.warm(row.modelData.kind, row.modelData.item?.id ?? "") }
                // drop songs here (dragged from a song list): only on your own playlists
                readonly property bool takes: row.modelData.kind === "playlist" && MusicStore.canEdit(row.modelData.item)
                DropArea {
                    id: drop
                    anchors.fill: parent
                    enabled: row.takes && MusicStore.dragging
                    keys: ["orbit-tracks"]
                    onDropped: MusicStore.addTracksTo(row.modelData.item, MusicStore.dragTracks)
                }
                Rectangle { x: 8; y: 4; width: parent.width - 16; height: 56; radius: 8; color: "transparent"
                    border.width: 2; border.color: "#1ED760"; visible: drop.containsDrag }
                TapHandler { acceptedButtons: Qt.LeftButton; onTapped: MusicStore.go(row.modelData.kind, row.modelData.item) }
                TapHandler { acceptedButtons: Qt.RightButton; onTapped: ev => { const p = row.mapToItem(null, ev.position.x, ev.position.y); MusicStore.openListMenu(row.modelData.kind, row.modelData.item, p.x, p.y) } }   // its menu (pin is in there)
            }
            OText { visible: list.count === 0 && root.wide; x: 16; y: 8; width: parent.width - 32; height: 20; text: MusicStore.libQuery.length > 0 ? "Nothing matches" : "Your library is loading"; font.pixelSize: 13; font.weight: Font.Normal; color: Qt.rgba(1, 1, 1, 0.45) }
        }
    }
}
