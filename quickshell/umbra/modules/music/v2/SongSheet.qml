import QtQuick
import Quickshell.Widgets
import qs.modules.music.orbit
import qs.modules.music

// The two sheets that act on one song: the song menu (the "..." button or a right click) and the playlist picker.
// Both fade in over the page, close on a click outside or Esc, and answer at once.
// The picker works like Spotify's: the song on top, a search box, New playlist, Liked Songs, then your playlists
// (only ones you can add to, the last ones you used first). Arrows move, Enter adds.
Item {
    id: root
    readonly property var t: MusicStore.menuTrack
    readonly property var pick: MusicStore.pickTrack
    readonly property real dpr: Screen.devicePixelRatio
    readonly property color green: "#1ED760"
    readonly property color sheet: "#F7232327"
    property string filter: ""
    property var recent: []                       // playlist ids, newest first
    property int sel: 0

    function artistOf(tr: var): var { return (tr?.artists ?? [])[0] ?? null }
    function close(): void { MusicStore.menuTrack = null; MusicStore.pickTrack = null; MusicStore.pickMany = [] }
    readonly property var many: MusicStore.pickMany.length > 1 ? MusicStore.pickMany : []      // several selected songs
    function countOf(l: var): int { return l?.tracks?.total ?? l?.items?.total ?? -1 }
    // yours, or shared with you to edit: Spotify refuses the rest
    function canAdd(l: var): bool {
        const me = MusicStore.me?.id ?? ""
        return me === "" || (l.owner?.id ?? me) === me || l.collaborative === true
    }

    readonly property var shownLists: {
        const q = root.filter.trim().toLowerCase()
        const all = MusicStore.lists.filter(l => l && root.canAdd(l))
        const rank = l => { const i = root.recent.indexOf(l.id); return i < 0 ? 999 : i }
        return all.filter(l => q.length === 0 || (l.name ?? "").toLowerCase().includes(q)).sort((a, b) => rank(a) - rank(b))
    }
    onShownListsChanged: root.sel = 0

    function add(list: var): void {
        const tr = root.pick; if (!tr) return
        if (root.many.length > 1) {
            const m = root.many
            root.recent = [list.id].concat(root.recent.filter(x => x !== list.id)).slice(0, 8)
            root.close(); MusicStore.addTracksTo(list, m); return
        }
        // like Spotify's "Save in": the sheet stays open and the playlist ticks on (a second click takes it out again)
        if (MusicStore.isIn(list.id, tr.uri)) {
            MusicStore.markIn(list.id, [tr.uri], false)
            MusicApi.removeFromPlaylist(list.id, tr.uri)
            MusicStore.tell("Removed from " + list.name)
            return
        }
        root.recent = [list.id].concat(root.recent.filter(x => x !== list.id)).slice(0, 8)
        MusicStore.markIn(list.id, [tr.uri], true)
        MusicStore.tellAction("Added to " + list.name, "Undo", () => { MusicStore.markIn(list.id, [tr.uri], false); MusicApi.removeFromPlaylist(list.id, tr.uri); MusicStore.tell("Removed from " + list.name) })
        MusicApi.addToPlaylist(list.id, tr.uri, ok => { if (!ok) { MusicStore.markIn(list.id, [tr.uri], false); MusicStore.tell("Couldn't add it to " + list.name) } })
    }
    function make(): void {
        const tr = root.pick; if (!tr) return
        const all = root.many.length > 1 ? root.many : [tr]
        const name = root.filter.trim().length > 0 ? root.filter.trim() : (tr.name ?? "New playlist")
        root.close()
        MusicApi.newPlaylist(name, p => {
            if (!p) { MusicStore.tell("Couldn't make a playlist"); return }
            MusicApi.addManyToPlaylist(p.id, all.map(t => t.uri), null); MusicStore.load(); MusicStore.tell("Made “" + (p.name ?? name) + "” with " + (all.length > 1 ? all.length + " songs" : "this song"))
        })
    }
    function likeIt(): void {
        const tr = root.pick; if (!tr) return
        if (root.many.length > 1) { const m = root.many; root.close(); MusicStore.likeTracks(m); return }
        MusicStore.pickTrack = null
        const was = MusicApi.likedMemo[tr.id] === true
        MusicApi.setLiked(tr.id, !was)
        if (MusicStore.itemId === tr.id) MusicStore.liked = !was
        MusicStore.tell(was ? "Removed from Liked Songs" : "Added to Liked Songs")
    }

    // the song a sheet is about: cover, name, artists
    component SongHead: Item {
        id: sh
        property var track: null
        height: 64
        ClippingRectangle {
            x: 0; anchors.verticalCenter: parent.verticalCenter; width: 48; height: 48; radius: 6; color: Qt.rgba(1, 1, 1, 0.08)
            Image { anchors.fill: parent; source: CoverCache.src(MusicStore.artOf(sh.track, true)); sourceSize: Qt.size(Math.ceil(48 * root.dpr), Math.ceil(48 * root.dpr)); fillMode: Image.PreserveAspectCrop; asynchronous: true; smooth: true; mipmap: true; cache: true }
        }
        Column { x: 60; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 60; spacing: 0
            EText { width: parent.width; height: 22; text: sh.track?.name ?? ""; font.pixelSize: 15; font.weight: Font.Bold }
            EText { width: parent.width; height: 20; text: MusicStore.artistsOf(sh.track); font.pixelSize: 13; color: Qt.rgba(1, 1, 1, 0.6) } }
    }

    // ---------------------------------------------------------------- the song menu
    Rectangle {
        anchors.fill: parent; color: "#73000000"
        visible: opacity > 0.01; opacity: root.t !== null ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 110; easing.type: Easing.OutQuad } }
        Hit { anchors.fill: parent; pointer: false; onTapped: root.close() }
        Keys.onEscapePressed: root.close()
        onVisibleChanged: if (visible) forceActiveFocus()
        Rectangle {
            id: card
            anchors.centerIn: parent; anchors.verticalCenterOffset: root.t !== null ? 0 : 12
            Behavior on anchors.verticalCenterOffset { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
            scale: root.t !== null ? 1 : 0.97
            Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
            width: 340; height: 92 + card.items.filter(x => !x.sep).length * 44 + 9 + 8; radius: 12
            color: root.sheet
            border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.10)
            readonly property bool liked: MusicApi.likedMemo[root.t?.id ?? ""] === true
            readonly property var items: [
                { i: "add", t: "Add to playlist", a: "playlist", more: true },
                { i: "favorite", t: card.liked ? "Remove from Liked Songs" : "Save to Liked Songs", a: "like", on: card.liked },
                { i: "queue_music", t: "Add to queue", a: "queue" },
                { i: "play_arrow", t: "Play now", a: "play" },
                { sep: true },
                { i: "person", t: root.artistOf(root.t) ? "Go to " + root.artistOf(root.t).name : "Go to artist", a: "artist" },
                { i: "album", t: "Go to album", a: "album" },
                { i: "link", t: "Copy song link", a: "link" }
            ]
            Hit { anchors.fill: parent; pointer: false }           // a click on the card never reaches the backdrop
            SongHead { x: 16; y: 12; width: parent.width - 32; track: root.t }
            Rectangle { x: 8; y: 84; width: parent.width - 16; height: 1; color: Qt.rgba(1, 1, 1, 0.08) }
            Column {
                x: 4; y: 92; width: parent.width - 8
                Repeater {
                    model: card.items
                    delegate: Item {
                        id: it
                        required property var modelData
                        width: parent.width; height: it.modelData.sep ? 9 : 44
                        Rectangle { visible: it.modelData.sep === true; x: 4; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 8; height: 1; color: Qt.rgba(1, 1, 1, 0.08) }
                        Item {
                            visible: it.modelData.sep !== true; anchors.fill: parent
                            Rectangle { anchors.fill: parent; anchors.margins: 2; radius: 6; color: ih.pressed ? Qt.rgba(1, 1, 1, 0.14) : (ih.hovered ? Qt.rgba(1, 1, 1, 0.09) : "transparent") }
                            OrbitIcon { x: 14; anchors.verticalCenter: parent.verticalCenter; name: it.modelData.i ?? ""; fill: it.modelData.on ? 1 : 0; size: 20; color: it.modelData.on ? root.green : (ih.hovered ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.75)) }
                            EText { x: 48; width: parent.width - 80; height: parent.height; text: it.modelData.t ?? ""; font.pixelSize: 14; font.weight: Font.Medium; color: ih.hovered ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.9) }
                            OrbitIcon { visible: it.modelData.more === true; anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter } name: "chevron_right"; size: 20; color: Qt.rgba(1, 1, 1, 0.6) }
                            Hit { id: ih; anchors.fill: parent
                                onTapped: {
                                    const tr = root.t
                                    if (!tr) return
                                    const a = it.modelData.a
                                    if (a === "playlist") { MusicStore.menuTrack = null; MusicStore.pickTrack = tr; return }
                                    // read what is needed first: closing the sheet takes its items (card, clip) away
                                    const wasLiked = card.liked
                                    if (a === "link") MusicStore.share("track", tr.id)
                                    const art = root.artistOf(tr)
                                    root.close()                // (this row is gone after this line: only locals below)
                                    if (a === "play") { Playback.optimistic(tr.name ?? "", MusicStore.artistsOf(tr), MusicStore.artOf(tr, true)); MusicApi.play(tr.uri, false, "") }
                                    else if (a === "queue") { MusicStore.know([tr]); MusicApi.queue(tr.uri); MusicStore.tell("Added to the queue") }
                                    else if (a === "artist") { if (art) MusicStore.go("artist", art) }
                                    else if (a === "album") { if (tr.album) MusicStore.go("album", tr.album) }
                                    else if (a === "like") {
                                        const on = !wasLiked
                                        MusicApi.setLiked(tr.id, on); if (MusicStore.itemId === tr.id) MusicStore.liked = on
                                        MusicStore.tell(on ? "Added to Liked Songs" : "Removed from Liked Songs")
                                    }
                                } }
                        }
                    }
                }
            }
        }
    }

    // ---------------------------------------------------------------- the playlist picker
    Rectangle {
        anchors.fill: parent; color: "#73000000"
        visible: opacity > 0.01; opacity: root.pick !== null ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 110; easing.type: Easing.OutQuad } }
        onVisibleChanged: if (visible) { root.filter = ""; search.text = ""; root.sel = 0; search.forceActiveFocus() }
        Hit { anchors.fill: parent; pointer: false; onTapped: root.close() }
        Rectangle {
            id: pcard
            anchors.centerIn: parent; anchors.verticalCenterOffset: root.pick !== null ? 0 : 12
            Behavior on anchors.verticalCenterOffset { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
            scale: root.pick !== null ? 1 : 0.97
            Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
            readonly property real headH: 176                   // head + search + New playlist + Liked Songs
            width: 420; height: Math.min(parent.height - 96, headH + 132 + Math.max(56, list.contentHeight) + 16 + 60); radius: 12
            color: root.sheet
            border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.10)
            Hit { anchors.fill: parent; pointer: false }

            // head: what you're adding
            EText { x: 20; y: 16; height: 20; text: "Add to playlist"; font.pixelSize: 12; font.weight: Font.Bold; font.letterSpacing: 0.6; color: Qt.rgba(1, 1, 1, 0.55) }
            Item { anchors { right: parent.right; rightMargin: 12 } y: 10; width: 32; height: 32
                Rectangle { anchors.fill: parent; radius: 16; color: xh.hovered ? Qt.rgba(1, 1, 1, 0.12) : "transparent" }
                OrbitIcon { anchors.centerIn: parent; name: "close"; size: 20; color: Qt.rgba(1, 1, 1, 0.8) }
                Hit { id: xh; anchors.fill: parent; onTapped: root.close() } }
            SongHead { x: 20; y: 36; width: parent.width - 40; track: root.pick; visible: root.many.length < 2 }
            Item {
                visible: root.many.length > 1; x: 20; y: 36; width: parent.width - 40; height: 64
                Rectangle { x: 0; anchors.verticalCenter: parent.verticalCenter; width: 48; height: 48; radius: 6; color: Qt.rgba(1, 1, 1, 0.10)
                    OrbitIcon { anchors.centerIn: parent; name: "library_music"; size: 24; color: "#FFFFFF" } }
                Column { x: 60; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 60
                    EText { width: parent.width; height: 22; text: root.many.length + " songs"; font.pixelSize: 15; font.weight: Font.Bold }
                    EText { width: parent.width; height: 20; text: root.many.slice(0, 3).map(t => t.name).join(", ") + (root.many.length > 3 ? "…" : ""); font.pixelSize: 13; color: Qt.rgba(1, 1, 1, 0.6) } }
            }

            // search box
            Rectangle {
                x: 16; y: 112; width: parent.width - 32; height: 40; radius: 6
                color: Qt.rgba(1, 1, 1, 0.08); border.width: search.activeFocus ? 2 : 0; border.color: Qt.rgba(1, 1, 1, 0.5)
                OrbitIcon { x: 12; anchors.verticalCenter: parent.verticalCenter; name: "search"; size: 20; color: Qt.rgba(1, 1, 1, 0.7) }
                TextInput { id: search; x: 42; width: parent.width - 56; anchors.verticalCenter: parent.verticalCenter; color: "#FFFFFF"; font.family: "Inter"; font.hintingPreference: Font.PreferNoHinting; font.pixelSize: 14; clip: true; selectByMouse: true
                    onTextChanged: root.filter = text
                    Keys.onEscapePressed: root.close()
                    Keys.onDownPressed: { root.sel = Math.min(root.shownLists.length - 1, root.sel + 1); list.positionViewAtIndex(root.sel, ListView.Contain) }
                    Keys.onUpPressed: { root.sel = Math.max(0, root.sel - 1); list.positionViewAtIndex(root.sel, ListView.Contain) }
                    Keys.onReturnPressed: { if (root.shownLists.length > 0) root.add(root.shownLists[root.sel]); else root.make() }
                    Keys.onEnterPressed: { if (root.shownLists.length > 0) root.add(root.shownLists[root.sel]); else root.make() } }
                EText { x: 42; height: 40; visible: search.text.length === 0; text: "Find a playlist"; font.pixelSize: 14; color: Qt.rgba(1, 1, 1, 0.45) }
            }

            // a row with a square tile on the left: New playlist, Liked Songs and every playlist use it
            component PickRow: Item {
                id: pr
                property string title
                property string sub: ""
                property string art: ""
                property string icon: ""
                property bool lit: false
                property bool done: false
                property bool likedTile: false
                signal tapped()
                height: 56
                Rectangle { anchors.fill: parent; radius: 6; color: prh.pressed ? Qt.rgba(1, 1, 1, 0.14) : ((prh.hovered || pr.lit) ? Qt.rgba(1, 1, 1, 0.09) : "transparent") }
                // the tile: a plain rounded square (Liked Songs gets Spotify's purple-to-blue), the cover clipped on top
                Rectangle {
                    id: tile
                    x: 8; anchors.verticalCenter: parent.verticalCenter; width: 40; height: 40; radius: 4
                    color: Qt.rgba(1, 1, 1, 0.10)
                    gradient: pr.likedTile ? likedGrad : null
                    Gradient { id: likedGrad; orientation: Gradient.Horizontal; GradientStop { position: 0; color: "#450AF5" } GradientStop { position: 1; color: "#8E8EE5" } }
                    OrbitIcon { anchors.centerIn: parent; name: pr.icon.length > 0 ? pr.icon : "music_note"; fill: pr.likedTile ? 1 : 0; size: 22; color: "#FFFFFF" }
                }
                ClippingRectangle {
                    visible: pr.art.length > 0; x: tile.x; y: tile.y; width: 40; height: 40; radius: 4; color: "transparent"
                    Image { anchors.fill: parent; source: pr.art.length > 0 ? CoverCache.src(pr.art) : ""; sourceSize: Qt.size(Math.ceil(40 * root.dpr), Math.ceil(40 * root.dpr)); fillMode: Image.PreserveAspectCrop; asynchronous: true; smooth: true; mipmap: true; cache: true }
                }
                Column { x: 60; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 60 - 44; spacing: 0
                    EText { width: parent.width; height: 20; text: pr.title; font.pixelSize: 14; font.weight: Font.Medium; color: "#FFFFFF" }
                    EText { visible: pr.sub.length > 0; width: parent.width; height: 18; text: pr.sub; font.pixelSize: 12; color: Qt.rgba(1, 1, 1, 0.55) } }
                // the right end: a green tick when the song is already there, otherwise a + on hover
                OrbitIcon { anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter } visible: pr.done || prh.hovered || pr.lit
                    name: pr.done ? "check_circle" : "add_circle"; fill: pr.done ? 1 : 0; size: 22; color: pr.done ? root.green : Qt.rgba(1, 1, 1, 0.8) }
                Hit { id: prh; anchors.fill: parent; onTapped: pr.tapped() }
            }

            PickRow { x: 8; y: 160; width: parent.width - 16; icon: "add"
                title: root.filter.trim().length > 0 ? "New playlist “" + root.filter.trim() + "”" : "New playlist"; onTapped: root.make() }
            PickRow { x: 8; y: 216; width: parent.width - 16; likedTile: true; icon: "favorite"; title: "Liked Songs"
                done: MusicApi.likedMemo[root.pick?.id ?? ""] === true; sub: done ? "Saved · click to remove" : ""
                visible: root.filter.trim().length === 0 || "liked songs".includes(root.filter.trim().toLowerCase()); onTapped: root.likeIt() }
            Rectangle { x: 16; y: 280; width: parent.width - 32; height: 1; color: Qt.rgba(1, 1, 1, 0.08) }
            // Done: tick as many playlists as you like, then close (Esc or a click outside does too)
            Rectangle { x: 0; y: parent.height - 60; width: parent.width; height: 1; color: Qt.rgba(1, 1, 1, 0.08) }
            Rectangle {
                anchors { right: parent.right; rightMargin: 16; bottom: parent.bottom; bottomMargin: 12 }
                width: doneText.implicitWidth + 36; height: 36; radius: 18
                color: doneH.pressed ? "#E0E0E0" : "#FFFFFF"
                scale: doneH.hovered ? 1.03 : 1
                Behavior on scale { NumberAnimation { duration: 90 } }
                EText { id: doneText; anchors.centerIn: parent; text: "Done"; font.pixelSize: 14; font.weight: Font.Bold; color: "#000000"; elide: Text.ElideNone }
                Hit { id: doneH; anchors.fill: parent; onTapped: root.close() }
            }
            ListView {
                id: list
                x: 8; y: 288; width: parent.width - 16; height: parent.height - 288 - 8 - 60; clip: true; boundsBehavior: Flickable.StopAtBounds
                model: root.shownLists
                delegate: PickRow {
                    id: pk
                    required property var modelData
                    required property int index
                    width: list.width
                    title: pk.modelData.name ?? ""
                    done: root.many.length <= 1 && MusicStore.isIn(pk.modelData.id, root.pick?.uri ?? "")
                    sub: { const n = root.countOf(pk.modelData); const r = root.recent.indexOf(pk.modelData.id) >= 0; return (pk.done ? "Added · click to remove" : (r ? "Recently added to" : "Playlist")) + (n >= 0 ? " · " + n + (n === 1 ? " song" : " songs") : "") }
                    art: MusicStore.artOf(pk.modelData, false)
                    icon: "queue_music"
                    lit: root.sel === pk.index && search.activeFocus
                    onTapped: root.add(pk.modelData)
                }
                EText { visible: list.count === 0; anchors.centerIn: parent; text: root.filter.length > 0 ? "No playlists match — press Enter to make one" : "No playlists yet"; color: Qt.rgba(1, 1, 1, 0.5); font.pixelSize: 13 }
            }
        }
    }
}
