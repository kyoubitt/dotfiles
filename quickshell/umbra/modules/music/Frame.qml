import QtQuick
import qs.modules.music

// The window: the sidebar on the left, the page in the middle, one panel on the right (queue, lyrics or song), the
// player along the bottom. All of it one sheet of glass, no gaps and no cards.
Item {
    id: root
    anchors.fill: parent
    signal closeWindow()
    readonly property bool narrow: width < 1250
    onNarrowChanged: MusicStore.narrow = narrow
    Component.onCompleted: MusicStore.narrow = narrow
    readonly property bool panelOn: MusicStore.panel !== ""
    readonly property bool panelOver: panelOn && narrow              // half a screen: over the page instead of beside it
    readonly property real stageH: height - player.height
    // the keys J, K, Enter and friends go to the list on the page
    function key(k: string): bool { const it = page.item; return !!(it && it.key && it.key(k)) }

    function newList(): void { side.create() }

    // with the lyrics beside the page the sidebar makes room for them; it is back when they close.
    // The settings have the window to themselves too
    Sidebar { id: side; height: root.stageH; visible: MusicStore.panel !== "lyrics" && MusicStore.page !== "settings" }

    // ---- the page and its ground: the top in the colour of its cover, the rest plain
    Item {
        id: stage
        x: side.visible ? side.width : 0; width: parent.width - x - (root.panelOn && !root.panelOver ? panel.width : 0); height: root.stageH
        readonly property var it: page.item
        readonly property real headH: Math.max(0, Math.min(height, it?.headH ?? 0))
        Rectangle { width: parent.width; height: stage.headH; color: stage.it?.headColor ?? "transparent" }
        Rectangle { y: stage.headH; width: parent.width; height: parent.height - y; color: OrbitStyle.page }

        // the empty part of the bar on top moves the window, a double click makes it big or small
        MouseArea {
            width: parent.width; height: OrbitStyle.bar
            onPressed: root.Window.window?.startSystemMove()
            onDoubleClicked: { const w = root.Window.window; if (w) w.maximized = !w.maximized }
        }

        Component { id: cHome; HomePage {} }
        Component { id: cSearch; SearchPage {} }
        Component { id: cList; CollectionPage {} }
        Component { id: cStats; StatsPage {} }
        Component { id: cProfile; ProfilePage {} }
        Component { id: cSettings; SettingsPage {} }
        readonly property var map: ({ home: cHome, search: cSearch, liked: cList, playlist: cList, album: cList, artist: cList, stats: cStats, profile: cProfile, settings: cSettings })
        readonly property bool own: MusicStore.page === "liked" || MusicStore.page === "playlist" || MusicStore.page === "album" || MusicStore.page === "artist"     // draws its own top
        Loader {
            id: page
            y: stage.own ? 0 : OrbitStyle.bar; width: parent.width; height: parent.height - y
            // the same kind of page again: rebuilt, or it would keep the old songs (in one call: no blank frame)
            function show(): void { const c = stage.map[MusicStore.page] ?? cHome; if (sourceComponent === c) { active = false; active = true } else sourceComponent = c }
            Component.onCompleted: show()
        }
        // back and forward land where you were scrolled, not at the top
        readonly property var flick: it?.flick ?? null
        property var scrolled: ({})
        property int shownAt: 0
        Connections { target: MusicStore
            function onAtChanged() {
                const f = stage.flick
                if (f) { const m = stage.scrolled; m[stage.shownAt] = f.contentY - (f.originY ?? 0); stage.scrolled = m }
                stage.shownAt = MusicStore.at
                page.show()
                restore.restart()
            } }
        // tried every frame or two until the page is tall enough (a saved page is there at once: no jump from the top)
        Timer { id: restore; interval: 16; repeat: true; property int tries: 0
            onRunningChanged: if (running) tries = 0
            onTriggered: {
                const f = stage.flick, y = stage.scrolled[MusicStore.at]
                if (!f || !(y > 0)) { stop(); return }
                f.contentY = Math.min((f.originY ?? 0) + y, (f.originY ?? 0) + Math.max(0, f.contentHeight - f.height))
                if (Math.abs(f.contentY - (f.originY ?? 0) - y) < 1 || ++tries > 25) stop()
            } }

        // the settings: beside the window's buttons, or at the end of the page when a panel has those
        IconButton {
            readonly property bool here: MusicStore.page === "settings"
            anchors { right: parent.right; rightMargin: root.panelOn && !root.panelOver ? 12 : 100 } y: 10
            icon: "settings"; size: 22; on: here; tip: here ? "Close settings" : "Settings"
            onTapped: { if (!here) MusicStore.openSettings(""); else MusicStore.closeSettings() }
        }
        // you
        Cover {
            id: you
            readonly property bool here: MusicStore.page === "profile"
            anchors { right: parent.right; rightMargin: (root.panelOn && !root.panelOver ? 12 : 100) + 46 } y: 16
            size: 28; round: true; icon: ""; url: (MusicStore.me?.images ?? [])[0]?.url ?? ""
            Rectangle { anchors.fill: parent; color: yh.hovered || you.here ? OrbitStyle.press : "transparent" }
            Label { visible: you.url === ""; anchors.fill: parent; horizontalAlignment: Text.AlignHCenter; size: 14; text: (MusicStore.name || "?").charAt(0).toUpperCase(); elide: Text.ElideNone }
            Hit { id: yh; anchors.fill: parent; tip: "Your profile"; onTapped: MusicStore.go("profile", null) }
        }
        Row {
            x: 20; y: Math.round(((stage.it?.barH ?? OrbitStyle.bar) - 40) / 2); spacing: 4
            IconButton { icon: "chevron_left"; size: 24; tip: "Back"; enabledish: MusicStore.canBack; onTapped: MusicStore.back() }
            IconButton { icon: "chevron_right"; size: 24; tip: "Forward"; enabledish: MusicStore.canForward; onTapped: MusicStore.forward() }
            Label { visible: !stage.own; leftPadding: 8; height: 40; size: 20; elide: Text.ElideNone
                text: ({ home: "Home", search: "Search", stats: "Stats", profile: "Profile", settings: "Settings" })[MusicStore.page] ?? "" }
        }
    }

    SidePanel { id: panel; visible: root.panelOn; x: parent.width - width; height: root.stageH; over: root.panelOver; roomy: !root.narrow }
    PlayerBar { id: player; y: root.stageH; width: parent.width }
    WindowButtons { anchors { right: parent.right; top: parent.top; rightMargin: 12; topMargin: 10 } onCloseWindow: root.closeWindow() }
}
