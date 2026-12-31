import QtQuick
import qs.modules.music

// Put a song (or the picked ones) in your playlists: type to find one, Enter adds, a second time takes it out again.
Sheet {
    id: root
    readonly property var pick: MusicStore.pickTrack
    shown: pick !== null
    onClosed: root.close()
    box.width: Math.min(500, width - 32); box.height: Math.min(height - 64, 220 + Math.max(52, list.contentHeight) + 72)
    property string filter: ""
    property var recent: []                       // playlist ids, newest first
    property int sel: 0

    function close(): void { MusicStore.pickTrack = null; MusicStore.pickMany = [] }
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


    onShownChanged: if (shown) { root.filter = ""; field.text = ""; root.sel = 0; field.input.forceActiveFocus() }
    readonly property string q: filter.trim()

    component PickRow: Item {
        id: pr
        property string title
        property string sub: ""
        property string icon: ""
        property string art: ""
        property bool lit: false
        property bool done: false
        signal tapped()
        width: root.box.width; height: 52
        Rectangle { x: 8; width: parent.width - 16; height: 52; radius: OrbitStyle.radius; color: prh.pressed ? OrbitStyle.picked : prh.hovered || pr.lit ? OrbitStyle.press : "transparent" }
        Cover { x: 20; anchors.verticalCenter: parent.verticalCenter; size: 38; icon: pr.icon; url: pr.art }
        Label { id: nm; x: 70; width: Math.min(implicitWidth, parent.width - 70 - 56 - (pr.sub ? 80 : 0)); height: 52; text: pr.title }
        Label { x: nm.x + nm.width + 12; width: parent.width - x - 48; height: 52; size: 14; text: pr.sub; color: OrbitStyle.sub }
        OrbitIcon { visible: pr.done || prh.hovered || pr.lit; anchors { right: parent.right; rightMargin: 20; verticalCenter: parent.verticalCenter } name: pr.done ? "check_circle" : "add_circle"; size: 20; color: pr.done ? OrbitStyle.accent : OrbitStyle.sub }
        Hit { id: prh; anchors.fill: parent; onTapped: pr.tapped() }
    }
    Label { x: 20; y: 16; width: parent.width - 76; height: 32; size: 20; text: "Add " + (root.many.length > 1 ? root.many.length + " songs" : "“" + (root.pick?.name ?? "") + "”") + " to" }
    IconButton { x: parent.width - 52; y: 12; icon: "close"; tip: "Close"; onTapped: root.close() }
    Field { id: field; x: 16; y: 60; width: parent.width - 32; height: 44; icon: "search"; hint: "Find a playlist, or name a new one"; onTextChanged: root.filter = text; onEscaped: root.close()
        input.Keys.onPressed: e => {
            if (e.key === Qt.Key_Down) root.sel = Math.min(root.shownLists.length - 1, root.sel + 1)
            else if (e.key === Qt.Key_Up) root.sel = Math.max(0, root.sel - 1)
            else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) { if (root.shownLists.length > 0) root.add(root.shownLists[root.sel]); else root.make() }
            else return
            list.positionViewAtIndex(root.sel, ListView.Contain); e.accepted = true
        } }
    PickRow { y: 112; icon: "add"; title: root.q !== "" ? "New playlist “" + root.q + "”" : "New playlist"; onTapped: root.make() }
    PickRow { y: 164; icon: "favorite"; title: "Liked Songs"; done: root.many.length < 2 && MusicApi.likedMemo[root.pick?.id ?? ""] === true; onTapped: root.likeIt() }
    ListView {
        id: list
        y: 216; width: parent.width; height: parent.height - y - 72; clip: true; boundsBehavior: Flickable.StopAtBounds
        model: root.shownLists
        delegate: PickRow {
            required property var modelData
            required property int index
            title: modelData.name ?? ""; art: MusicStore.artOf(modelData, false); icon: "music_note"
            done: root.many.length <= 1 && MusicStore.isIn(modelData.id, root.pick?.uri ?? "")
            sub: { const n = root.countOf(modelData); return n >= 0 ? n + (n === 1 ? " song" : " songs") : "" }
            lit: root.sel === index && field.input.activeFocus
            onTapped: root.add(modelData)
        }
        Label { visible: list.count === 0; x: 20; height: 52; color: OrbitStyle.sub; text: root.q !== "" ? "None called that. Enter makes it." : "You have no playlists yet" }
    }
    PushButton { main: true; anchors { right: parent.right; rightMargin: 16; bottom: parent.bottom; bottomMargin: 16 } text: "Done"; onTapped: root.close() }
}
