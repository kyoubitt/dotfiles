import QtQuick
import qs.modules.music

// The one menu: a song, a playlist, album or artist, the player's ⋯, the sleep timer, how to sort. Opens at the pointer. Arrows and
// Enter work, and so does the key written at the end of a row.
Item {
    id: root
    anchors.fill: parent
    readonly property var m: MusicStore.menu
    visible: m !== null
    property int sel: -1
    function close(): void { MusicStore.menu = null }
    onMChanged: { sel = -1; if (m) Qt.callLater(() => { if (root.visible) root.forceActiveFocus() }) }
    readonly property var letters: ({ E: Qt.Key_E, A: Qt.Key_A, B: Qt.Key_B, G: Qt.Key_G, D: Qt.Key_D, C: Qt.Key_C, S: Qt.Key_S, P: Qt.Key_P, O: Qt.Key_O, F: Qt.Key_F, M: Qt.Key_M, H: Qt.Key_H, X: Qt.Key_X, Delete: Qt.Key_Delete, "?": Qt.Key_Question })

    // each row: { i: icon, t: text, k: key, f: what it does, on: ticked, gap: room above, stay: the menu stays open }
    readonly property var rows: {
        const m = root.m
        return !m ? [] : m.type === "song" ? root.song(m) : m.type === "list" ? root.list(m) : m.type === "sleep" ? root.sleep() : m.type === "sort" ? root.sort(m) : root.more(m)
    }
    function song(m: var): var {
        const t = m.track, many = m.many ?? [], a = (t?.artists ?? [])[0], liked = MusicApi.likedMemo[t?.id ?? ""] === true
        const out = []
        if (many.length === 0) out.push({ i: "play_arrow", t: "Play now", k: "Enter", f: () => { Playback.optimistic(t.name ?? "", MusicStore.artistsOf(t), MusicStore.artOf(t, true)); if (m.play) m.play(); else MusicApi.play(t.uri, false, "") } })
        out.push({ i: "queue_music", t: many.length ? "Add " + many.length + " songs to queue" : "Add to queue", k: "E", f: () => { if (many.length) { m.queue(); return } MusicStore.know([t]); MusicApi.queue(t.uri); MusicStore.tell("Added to the queue") } })
        out.push({ i: "playlist_add", t: "Add to a playlist", k: "A", f: () => { if (many.length) m.add(); else { MusicStore.pickMany = []; MusicStore.pickTrack = t } } })
        if (many.length) out.push({ i: "favorite", t: "Save all to Liked Songs", k: "B", f: () => MusicStore.likeTracks(many) })
        else {
            out.push({ i: "favorite", t: liked ? "Remove from Liked Songs" : "Save to Liked Songs", k: "B", on: liked, f: () => { MusicApi.setLiked(t.id, !liked); if (MusicStore.itemId === t.id) MusicStore.liked = !liked; MusicStore.tell(liked ? "Removed from Liked Songs" : "Added to Liked Songs") } })
            if (a?.id) out.push({ i: "person", t: "Go to " + a.name, k: "G", gap: true, f: () => { MusicStore.immersive = false; MusicStore.go("artist", a) } })
            if (t?.album?.id) out.push({ i: "album", t: "Go to album", k: "D", gap: !a?.id, f: () => { MusicStore.immersive = false; MusicStore.go("album", t.album) } })
            out.push({ i: "link", t: "Copy song link", k: "C", f: () => MusicStore.share("track", t.id) })
            out.push({ i: "close", t: "Never play this", k: "X", gap: true, f: () => MusicStore.toTrash(t) })
        }
        if (m.remove) out.push({ i: "delete", t: "Remove from " + m.from, k: "Delete", gap: many.length > 0, f: m.remove })
        return out
    }
    function list(m: var): var {
        const it = m.item, kind = m.kind
        if (!it) return []
        const out = [
            { i: "play_arrow", t: "Play", k: "Enter", f: () => MusicStore.playCard(it) },
            { i: "shuffle", t: "Shuffle play", k: "S", f: () => MusicStore.shufflePlay(it) },
            { i: "queue_music", t: "Add to queue", k: "E", f: () => MusicStore.queueAll(it) },
            { i: "open_in_new", t: "Open", k: "O", gap: true, f: () => MusicStore.go(kind, it) },
            { i: "push_pin", t: MusicStore.isPinned(it.id) ? "Unpin" : "Pin to the top", k: "P", f: () => MusicStore.togglePin(it.id) },
            { i: "visibility", t: MusicStore.isHidden(it.id) ? "Show in the sidebar" : "Hide from the sidebar", k: "H", f: () => MusicStore.toggleHidden(it.id) }]
        if (kind === "playlist" && MusicStore.canEdit(it)) out.push({ i: "edit", t: "Edit details", k: "D", gap: true, f: () => { MusicStore.go("playlist", it); MusicStore.editList = it } })
        out.push({ i: "link", t: "Copy link", k: "C", gap: out.length === 6, f: () => MusicStore.share(kind, it.id) })
        return out
    }
    function more(m: var): var {
        return [
            { i: "bedtime", t: MusicStore.sleepOn ? "Sleep timer, " + MusicStore.sleepLeft : "Sleep timer", k: "S", on: MusicStore.sleepOn, next: true, stay: true, f: () => MusicStore.menu = { type: "sleep", x: m.x, y: m.y, up: true } },
            { i: "all_inclusive", t: "Autoplay", on: MusicStore.autoplay, stay: true, f: () => MusicStore.autoplay = !MusicStore.autoplay },
            { i: "auto_awesome", t: "Suggested songs", on: MusicStore.suggest, stay: true, f: () => MusicStore.suggest = !MusicStore.suggest },
            { i: "shuffle", t: "Mix my playlists", on: MusicStore.mix, stay: true, f: () => MusicStore.toggleMix() },
            { i: "fullscreen", t: "Lyrics in full screen", k: "F", gap: true, f: () => MusicStore.immersive = true },
            { i: "picture_in_picture_alt", t: "Mini player", k: "M", on: MusicStore.miniOpen, f: () => MusicStore.miniOpen = !MusicStore.miniOpen },
            { i: "bolt", t: "Shortcuts", k: "?", gap: true, f: () => MusicStore.helpOpen = true },
            { i: "settings", t: "Playback settings", f: () => MusicStore.openSettings("playback") }]
    }
    // how the sidebar is sorted
    function sort(m: var): var {
        const out = [["recent", "schedule", "Recent"], ["az", "sort", "A to Z"]]
        if (m.kind === "album") out.push(["added", "add", "Recently added"])
        return out.map(x => ({ i: x[1], t: x[2], on: m.now === x[0], f: () => MusicStore.libSort = x[0] }))
    }
    function sleep(): var {
        return [[0, "Off"], [15, "15 minutes"], [30, "30 minutes"], [45, "45 minutes"], [60, "1 hour"], [-1, "End of this song"]].map(x => ({ i: x[0] === 0 ? "close" : "bedtime", t: x[1], on: MusicStore.sleepChoice === x[0], f: () => MusicStore.setSleep(x[0]) }))
    }
    // (read before closing: closing takes the row away)
    function run(r: var): void { if (!r) return; const f = r.f; if (!r.stay) root.close(); f() }

    focus: visible
    Keys.onPressed: e => {
        const n = root.rows.length
        if (e.key === Qt.Key_Escape) root.close()
        else if (e.key === Qt.Key_Down || e.key === Qt.Key_J || e.key === Qt.Key_Tab) root.sel = (root.sel + 1) % n
        else if (e.key === Qt.Key_Up || e.key === Qt.Key_K) root.sel = root.sel <= 0 ? n - 1 : root.sel - 1
        else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space) root.run(root.rows[Math.max(0, root.sel)])
        else { const r = root.rows.find(x => x.k && root.letters[x.k] === e.key); if (r) root.run(r) }
        e.accepted = true
    }
    MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; hoverEnabled: true; onPressed: root.close(); onWheel: root.close() }

    readonly property point at: m ? root.mapFromItem(null, m.x, m.y) : Qt.point(0, 0)
    Popup {
        id: card
        width: root.m?.type === "sort" ? 240 : 336; height: col.height + 12
        // down and right of the pointer; the other way near an edge
        x: Math.max(8, root.at.x + width + 8 > root.width ? root.at.x - width : root.at.x)
        y: Math.max(8, root.m?.up || root.at.y + height + 8 > root.height ? root.at.y - height : root.at.y)
        Column {
            id: col
            x: 6; y: 6; width: parent.width - 12
            Repeater {
                model: root.rows
                delegate: Item {
                    id: row
                    required property var modelData
                    required property int index
                    readonly property bool lit: hit.hovered || root.sel === index
                    width: col.width; height: 40 + (modelData.gap ? 10 : 0)
                    Item {
                        anchors.bottom: parent.bottom; width: parent.width; height: 40
                        Rectangle { anchors.fill: parent; radius: OrbitStyle.radius; color: hit.pressed ? OrbitStyle.picked : row.lit ? OrbitStyle.press : "transparent" }
                        OrbitIcon { x: 12; anchors.verticalCenter: parent.verticalCenter; name: row.modelData.i; size: 20; color: row.modelData.on ? OrbitStyle.accent : row.lit ? OrbitStyle.text : OrbitStyle.sub }
                        Label { x: 44; width: parent.width - 54 - (end.text !== "" ? end.width + 10 : row.modelData.on || row.modelData.next ? 26 : 0); height: 40; text: row.modelData.t }
                        Label { id: end; anchors { right: parent.right; rightMargin: 10 } height: 40; size: 14; text: row.modelData.next ? "" : row.modelData.k ?? ""; color: OrbitStyle.faint; elide: Text.ElideNone }
                        OrbitIcon { visible: row.modelData.next === true || (row.modelData.on === true && end.text === ""); anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter } name: row.modelData.next ? "chevron_right" : "check"; size: 20; color: row.modelData.next ? OrbitStyle.sub : OrbitStyle.accent }
                        Hit { id: hit; anchors.fill: parent; onHoveredChanged: if (hovered) root.sel = row.index; onTapped: root.run(row.modelData) }
                    }
                }
            }
        }
    }
}
