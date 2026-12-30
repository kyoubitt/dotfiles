import QtQuick
import Quickshell.Widgets
import qs.modules.music.orbit
import qs.modules.music

// The top bar, laid out like Spotify's: back / forward on the left, Home and the search box in the middle, your
// profile on the right. Results drop down under the box as you type, grouped into Songs, Artists, Albums and
// Playlists; arrows pick one, Enter opens or plays it, "See all results" opens the full page. Ctrl+K jumps here.
Item {
    id: root
    height: 56
    readonly property real dpr: Screen.devicePixelRatio
    readonly property color green: "#1ED760"
    property var res: null
    property int pick: -1

    function focusBox(): void { box.forceActiveFocus(); box.selectAll() }
    Shortcut { sequence: "Ctrl+K"; onActivated: root.focusBox() }
    Shortcut { sequence: "Alt+Left"; onActivated: MusicStore.back() }
    Shortcut { sequence: "Alt+Right"; onActivated: MusicStore.forward() }
    // going to Search puts the cursor in the box; going anywhere else takes it out (or "Recent searches" hung over the page)
    Connections { target: MusicStore; function onPageChanged() { if (MusicStore.page === "search") root.focusBox(); else box.focus = false } }

    // what the dropdown shows: songs, then artists, albums, playlists. `head` marks the first row of each group.
    readonly property var rows: {
        const out = []
        if (!res) return out
        const add = (list, n, kind, label, sub) => {
            const items = (list ?? []).filter(x => x).slice(0, n)
            items.forEach((x, i) => out.push({ kind: kind, item: x, title: x.name, sub: sub(x), head: i === 0 ? label : "" }))
        }
        add(res.tracks?.items, 4, "track", "Songs", t => MusicStore.artistsOf(t))
        add(res.artists?.items, 3, "artist", "Artists", a => "Artist")
        add(res.albums?.items, 3, "album", "Albums", a => "Album · " + MusicStore.artistsOf(a))
        add(res.playlists?.items, 3, "playlist", "Playlists", l => "Playlist" + (l.owner?.display_name ? " · " + l.owner.display_name : ""))
        return out
    }
    readonly property bool typed: box.text.trim().length >= 2
    // on the Search page the results are the page itself, so no dropdown there
    readonly property bool open: box.activeFocus && MusicStore.page !== "search" && (typed ? true : MusicStore.searchHistory.length > 0)

    function act(r: var): void {
        if (r.kind === "track") { Playback.optimistic(r.item.name ?? "", MusicStore.artistsOf(r.item), MusicStore.artOf(r.item, true)); MusicApi.play(r.item.uri, false, "") }
        else MusicStore.go(r.kind, r.item)
        box.focus = false
    }
    function seeAll(): void { MusicStore.go("search", null); box.focus = false }

    // the empty parts of the bar are the title bar: drag to move , double click to maximise
    MouseArea {
        anchors.fill: parent; anchors.rightMargin: -90; anchors.topMargin: -8     // up to the window's top edge
        onPressed: root.Window.window?.startSystemMove()
        onDoubleClicked: { const w = root.Window.window; if (w) { if (w.visibility === Window.Maximized) w.showNormal(); else w.showMaximized() } }
    }

    Timer { id: deb; interval: 110
        onTriggered: { const q = box.text.trim(); if (q.length > 1) MusicApi.search(q, r => { if (root && box && box.text.trim() === q) { root.res = r; root.pick = -1 } }); else root.res = null } }

    // a round icon button in Spotify's style: dark disc, brighter on hover, slightly smaller while pressed
    component Round: Item {
        id: rb
        property string icon
        property real size: 32
        property real iconSize: 22
        property bool enabledish: true
        property bool filled: false
        property string tip: ""
        signal tapped()
        width: size; height: size
        opacity: enabledish ? 1 : 0.4
        scale: rbh.pressed && enabledish ? 0.94 : 1
        Behavior on scale { NumberAnimation { duration: 80 } }
        Rectangle { anchors.fill: parent; radius: width / 2; color: rbh.hovered && rb.enabledish ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(1, 1, 1, 0.08)
            Behavior on color { ColorAnimation { duration: 90 } } }
        OrbitIcon { anchors.centerIn: parent; name: rb.icon; size: rb.iconSize; fill: rb.filled ? 1 : 0; color: rbh.hovered && rb.enabledish ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.82) }
        Hit { id: rbh; anchors.fill: parent; tip: rb.tip; pointer: rb.enabledish; onTapped: if (rb.enabledish) rb.tapped() }
    }

    // ---- back / forward
    Row {
        x: 4; anchors.verticalCenter: parent.verticalCenter; spacing: 8
        Round { icon: "chevron_left"; tip: "Go back"; enabledish: MusicStore.canBack; onTapped: MusicStore.back() }
        Round { icon: "chevron_right"; tip: "Go forward"; enabledish: MusicStore.canForward; onTapped: MusicStore.forward() }
    }

    // ---- Home + the box, centred
    // (the box makes room for whatever sits on the right, e.g. the rate-limit pill, so they never overlap)
    readonly property real rightW: Math.max(120, rightRow.width + 20)
    readonly property real fieldW: Math.max(220, Math.min(480, width - 2 * root.rightW - 56))
    Row {
        id: mid
        x: Math.max(88, Math.min(Math.round((root.width - 56 - root.fieldW) / 2), Math.round(root.width - root.rightW - 64 - root.fieldW))); anchors.verticalCenter: parent.verticalCenter; spacing: 8
        Round { size: 48; iconSize: 26; icon: "home"; tip: "Home"; filled: MusicStore.page === "home"; onTapped: MusicStore.go("home", null) }
        Rectangle {
            id: field
            width: root.fieldW; height: 48; radius: 24
            color: box.activeFocus ? Qt.rgba(1, 1, 1, 0.12) : (fh.hovered ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(1, 1, 1, 0.07))
            border.width: box.activeFocus ? 2 : 1; border.color: box.activeFocus ? "#FFFFFF" : (fh.hovered ? Qt.rgba(1, 1, 1, 0.24) : Qt.rgba(1, 1, 1, 0.12))
            Behavior on color { ColorAnimation { duration: 90 } }
            HoverHandler { id: fh; cursorShape: Qt.IBeamCursor }
            TapHandler { onTapped: box.forceActiveFocus() }
            OrbitIcon { x: 14; anchors.verticalCenter: parent.verticalCenter; name: "search"; size: 24; color: box.activeFocus || fh.hovered ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.65) }
            TextInput {
                id: box
                x: 48; width: parent.width - 48 - 60; anchors.verticalCenter: parent.verticalCenter
                color: "#FFFFFF"; font.family: "Inter"; font.hintingPreference: Font.PreferNoHinting; font.pixelSize: 15; font.weight: Font.Medium; clip: true; selectByMouse: true
                selectionColor: Qt.rgba(1, 1, 1, 0.3)
                text: MusicStore.query
                onTextChanged: { MusicStore.query = text; deb.restart() }
                Keys.onDownPressed: root.pick = Math.min(root.rows.length - 1, root.pick + 1)
                Keys.onUpPressed: root.pick = Math.max(-1, root.pick - 1)
                Keys.onReturnPressed: { if (root.pick >= 0 && root.pick < root.rows.length) root.act(root.rows[root.pick]); else root.seeAll() }
                Keys.onEnterPressed: { if (root.pick >= 0 && root.pick < root.rows.length) root.act(root.rows[root.pick]); else root.seeAll() }
                Keys.onEscapePressed: { if (text.length > 0) text = ""; else focus = false }
            }
            OText { x: 48; height: 48; visible: box.text.length === 0; text: "What do you want to play?"; font.pixelSize: 15; color: Qt.rgba(1, 1, 1, 0.5) }
            // right end: Ctrl K hint and "Browse" (the search page) when empty, a clear button when typed
            Row {
                anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter } spacing: 6
                OText { visible: box.text.length === 0 && !box.activeFocus && field.width > 320; anchors.verticalCenter: parent.verticalCenter; height: 20; rightPadding: 8; text: "Ctrl K"; font.family: OrbitStyle.mono; font.pixelSize: 11; font.weight: Font.Normal; color: Qt.rgba(1, 1, 1, 0.35); elide: Text.ElideNone }
                Item { visible: box.text.length > 0; anchors.verticalCenter: parent.verticalCenter; width: 36; height: 36
                    Rectangle { anchors.fill: parent; radius: 18; color: bh.hovered ? Qt.rgba(1, 1, 1, 0.12) : "transparent" }
                    OrbitIcon { anchors.centerIn: parent; name: "close"; size: 22
                        color: bh.hovered || (MusicStore.page === "search" && box.text.length === 0) ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.65) }
                    Hit { id: bh; anchors.fill: parent; onTapped: { if (box.text.length > 0) { box.text = ""; box.forceActiveFocus() } else MusicStore.go("search", null) } } }
            }
        }
    }

    // ---- right side: Spotify's rate limit (so you can see why things are saved copies), then you
    Row {
        id: rightRow
        anchors { right: parent.right; rightMargin: 4; verticalCenter: parent.verticalCenter } spacing: 10
        // (small: a clock and the time left; the whole story is in its tooltip, so the search box stays centred)
        Rectangle {
            visible: MusicApi.limited; anchors.verticalCenter: parent.verticalCenter
            height: 32; width: limRow.implicitWidth + 22; radius: 16
            color: limH.hovered ? Qt.rgba(1, 0.75, 0.3, 0.22) : Qt.rgba(1, 0.75, 0.3, 0.12); border.width: 1; border.color: Qt.rgba(1, 0.75, 0.3, 0.40)
            Row { id: limRow; anchors.centerIn: parent; spacing: 5
                OrbitIcon { anchors.verticalCenter: parent.verticalCenter; name: "schedule"; size: 15; color: "#FFD58A" }
                OText { anchors.verticalCenter: parent.verticalCenter; text: MusicApi.limitLeft.replace(" min", "m").replace(" h ", "h ").replace(/h \d+m$/, "h"); font.pixelSize: 12; font.weight: Font.DemiBold; color: "#FFD58A"; elide: Text.ElideNone }
            }
            Hit { id: limH; anchors.fill: parent
                  tip: "Spotify asked Orbit to slow down (" + MusicApi.limitLeft + " left). Click to try again now"
                  onTapped: { MusicApi.clearLimit(); MusicStore.load(true); MusicStore.tell("Trying Spotify again\u2026") } }
        }
        // avatar: your Spotify picture (or your initial) in a dark ring
        Item {
            id: me
            anchors.verticalCenter: parent.verticalCenter; width: 48; height: 48
            scale: mh.pressed ? 0.94 : (mh.hovered ? 1.04 : 1)
            Behavior on scale { NumberAnimation { duration: 90 } }
            Rectangle { anchors.fill: parent; radius: 24; color: mh.hovered ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, 0.08) }
            readonly property string pic: (MusicStore.me?.images ?? [])[0]?.url ?? ""
            ClippingRectangle {
                anchors.centerIn: parent; width: 32; height: 32; radius: 16; color: "#F59B23"
                Image { visible: me.pic.length > 0; anchors.fill: parent; source: CoverCache.src(me.pic); sourceSize: Qt.size(Math.ceil(32 * root.dpr), Math.ceil(32 * root.dpr)); fillMode: Image.PreserveAspectCrop; asynchronous: true; smooth: true; mipmap: true; cache: true }
            }
            OText { anchors.centerIn: parent; visible: me.pic.length === 0; text: (MusicStore.name || "?").charAt(0).toUpperCase(); font.pixelSize: 14; font.weight: Font.Bold; color: "#000000"; elide: Text.ElideNone }
            Hit { id: mh; anchors.fill: parent; onTapped: MusicStore.go("profile", null) }
        }
    }

    // ---- the dropdown
    Rectangle {
        id: drop
        visible: opacity > 0.01
        opacity: root.open ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 90; easing.type: Easing.OutQuad } }
        x: mid.x + field.x; y: mid.y + field.y + field.height + 8 + (root.open ? 0 : -6); width: field.width
        Behavior on y { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
        height: Math.min(520, list.contentHeight + (seeRow.visible ? 56 : 0) + 16); z: 30
        radius: 16
        color: "#F2202024"
        border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.12)
        ListView {
            id: list
            x: 8; y: 8; width: parent.width - 16; height: parent.height - 16 - (seeRow.visible ? 56 : 0)
            clip: true; interactive: contentHeight > height; boundsBehavior: Flickable.StopAtBounds
            onCountChanged: positionViewAtBeginning()
            Connections { target: root; function onPickChanged() { if (root.pick >= 0) list.positionViewAtIndex(root.pick, ListView.Contain) } }
            // "Recent searches" with a Clear button, only when nothing is typed yet
            header: Item {
                width: list.width; height: !root.typed && MusicStore.searchHistory.length > 0 ? 36 : 0
                visible: height > 0
                OText { x: 12; height: 36; text: "Recent searches"; font.pixelSize: 14; font.weight: Font.Bold }
                OText {
                    anchors { right: parent.right; rightMargin: 12 } height: 36; text: "Clear all"; font.pixelSize: 13; elide: Text.ElideNone
                    font.underline: clh.hovered; color: clh.hovered ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.6)
                    Hit { id: clh; anchors.fill: parent; onTapped: { MusicStore.clearHistory(); box.forceActiveFocus() } }
                }
            }
            model: root.typed ? root.rows : MusicStore.searchHistory.map(h => ({ kind: "history", title: h, sub: "", head: "" }))
            delegate: Item {
                id: dr
                required property var modelData
                required property int index
                readonly property bool isHead: (dr.modelData.head ?? "").length > 0
                readonly property bool lit: root.pick === dr.index || dh.hovered
                width: list.width; height: 56 + (isHead ? 32 : 0)
                // group title ("Songs", "Artists" ...)
                OText { visible: dr.isHead; x: 12; y: dr.index === 0 ? 0 : 6; height: 26; text: dr.modelData.head ?? ""; font.pixelSize: 14; font.weight: Font.Bold }
                Item {
                    id: body
                    y: dr.isHead ? 32 : 0; width: parent.width; height: 56
                    Rectangle { anchors.fill: parent; radius: 8; color: dr.lit ? Qt.rgba(1, 1, 1, 0.10) : "transparent" }
                    ClippingRectangle {
                        id: thumb
                        x: 8; y: 8; width: 40; height: 40; radius: dr.modelData.kind === "artist" ? 20 : 4; color: Qt.rgba(1, 1, 1, 0.08)
                        Image { visible: dr.modelData.kind !== "history"; anchors.fill: parent; source: dr.modelData.kind === "history" ? "" : CoverCache.src(MusicStore.artOf(dr.modelData.item, true)); sourceSize: Qt.size(Math.ceil(40 * root.dpr), Math.ceil(40 * root.dpr)); fillMode: Image.PreserveAspectCrop; asynchronous: true; smooth: true; mipmap: true; cache: true }
                    }
                    OrbitIcon { visible: dr.modelData.kind === "history"; anchors.centerIn: thumb; name: "history"; size: 20; color: Qt.rgba(1, 1, 1, 0.6) }
                    // a play glyph over the cover while hovered, like Spotify (on top of the clip, not inside it)
                    Rectangle { visible: dr.lit && dr.modelData.kind !== "history"; x: thumb.x; y: thumb.y; width: thumb.width; height: thumb.height; radius: thumb.radius; color: "#8C000000"
                        OrbitIcon { anchors.centerIn: parent; name: dr.modelData.kind === "track" ? "play_arrow" : "arrow_forward"; fill: 1; size: 22; color: "#FFFFFF" } }
                    Column { x: 60; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 60 - (acts.visible ? acts.width + 12 : 12); spacing: 0
                        OText { width: parent.width; height: 22; text: dr.modelData.title; font.pixelSize: 14 }
                        OText { visible: (dr.modelData.sub ?? "").length > 0; width: parent.width; height: 18; text: dr.modelData.sub ?? ""; font.pixelSize: 12; font.weight: Font.Normal; color: Qt.rgba(1, 1, 1, 0.55) } }
                    // (setting the text rebuilds this list and this row goes away: keep box in a local)
                    Hit { anchors.fill: parent; id: dh
                        onTapped: { if (dr.modelData.kind === "history") { const b = box; b.text = dr.modelData.title; b.forceActiveFocus() } else root.act(dr.modelData) } }
                    // songs: add to queue / add to a playlist, right in the dropdown
                    Row {
                        id: acts
                        visible: dr.modelData.kind === "track" && dr.lit
                        anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter } spacing: 2
                        Repeater {
                            model: [{ i: "queue_music", a: "q" }, { i: "add_circle", a: "p" }]
                            delegate: Item {
                                id: ab
                                required property var modelData
                                width: 36; height: 36
                                Rectangle { anchors.fill: parent; radius: 18; color: abh.hovered ? Qt.rgba(1, 1, 1, 0.14) : "transparent" }
                                OrbitIcon { anchors.centerIn: parent; name: ab.modelData.i; size: 22; color: abh.hovered ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.75) }
                                Hit { id: abh; anchors.fill: parent
                                    onTapped: { if (ab.modelData.a === "q") { MusicStore.know([dr.modelData.item]); MusicApi.queue(dr.modelData.item.uri); MusicStore.tell("Added to the queue") } else { box.focus = false; MusicStore.pickTrack = dr.modelData.item } } }
                            }
                        }
                    }
                    // history rows: remove just this one
                    Item {
                        visible: dr.modelData.kind === "history" && dr.lit
                        anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter } width: 32; height: 32
                        Rectangle { anchors.fill: parent; radius: 16; color: xh.hovered ? Qt.rgba(1, 1, 1, 0.14) : "transparent" }
                        OrbitIcon { anchors.centerIn: parent; name: "close"; size: 18; color: Qt.rgba(1, 1, 1, 0.75) }
                        Hit { id: xh; anchors.fill: parent; onTapped: { MusicStore.forgetSearch(dr.modelData.title); box.forceActiveFocus() } }
                    }
                }
            }
        }
        Item {
            id: seeRow
            visible: root.typed
            x: 8; y: parent.height - 56; width: parent.width - 16; height: 48
            Rectangle { x: 0; y: -4; width: parent.width; height: 1; color: Qt.rgba(1, 1, 1, 0.08) }
            Rectangle { anchors.fill: parent; radius: 8; color: sh.hovered ? Qt.rgba(1, 1, 1, 0.10) : "transparent" }
            Row { anchors.centerIn: parent; spacing: 8
                OrbitIcon { anchors.verticalCenter: parent.verticalCenter; name: "search"; size: 18; color: "#FFFFFF" }
                OText { anchors.verticalCenter: parent.verticalCenter; text: "See all results for “" + box.text.trim() + "”"; font.pixelSize: 13; font.weight: Font.DemiBold; elide: Text.ElideNone } }
            Hit { id: sh; anchors.fill: parent; onTapped: root.seeAll() }
        }
    }
}
