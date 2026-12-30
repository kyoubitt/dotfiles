import QtQuick
import Quickshell.Widgets
import qs.modules.music.orbit
import qs.modules.music

// The new Orbit frame, laid out like Spotify: your library on the left, the page in the middle, the player across the
// bottom. Every piece is 8 px from the next and from the window edge, so no space is wasted.
Item {
    id: root
    anchors.fill: parent
    signal openImmersive()
    onWidthChanged: MusicStore.narrow = root.width < 1150
    Component.onCompleted: { MusicStore.narrow = root.width < 1150; MusicStore.nowOpen = false }
    // the right-hand panel: only when asked for and when the window is wide enough
    readonly property bool panelOn: false

    // writes a line to the log when the window freezes for more than 150 ms
    property double lastTick: Date.now()
    Timer { interval: 50; repeat: true; running: true
        onTriggered: { const n = Date.now(), d = n - root.lastTick; root.lastTick = n; if (d > 150) console.log("[perf] ui stall " + (d - 50) + " ms") } }

    Backdrop2 { anchors.fill: parent; visible: MusicStore.glass }

    Library2 { id: library; x: 8; y: 8; height: parent.height - bar.height - 24 }


    TopBar2 { id: top; z: 20; x: library.x + library.width + 8; y: 8; width: parent.width - x - 8 - 90 }      // 90: the window buttons

    ClippingRectangle {
        id: stage
        x: library.x + library.width + 8; y: top.y + top.height + 8
        width: parent.width - x - 8; height: parent.height - y - bar.height - 16
        radius: MusicStore.glass ? 20 : 8
        color: MusicStore.glass ? Qt.rgba(1, 1, 1, 0.045) : "#121212"
        border.width: MusicStore.glass ? 1 : 0; border.color: Qt.rgba(1, 1, 1, 0.09)
        // the old pages still fill this until the new ones replace them one by one
        Component { id: cHome; Home2 {} }
        Component { id: cSearch; Search2 {} }
        Component { id: cLiked; Collection2 {} }
        Component { id: cLibrary; Home2 {} }
        Component { id: cPlaylist; Collection2 {} }
        Component { id: cAlbum; Collection2 {} }
        Component { id: cArtist; Collection2 {} }
        Component { id: cStats; Stats2 {} }
        Component { id: cProfile; ProfileView {} }
        readonly property var map: ({ home: cHome, search: cSearch, liked: cLiked, library: cLibrary, playlist: cPlaylist, album: cAlbum, artist: cArtist, stats: cStats, profile: cProfile })
        Loader {
            id: page
            width: parent.width; height: parent.height
            onLoaded: { if (item) { item.width = Qt.binding(() => page.width); item.height = Qt.binding(() => page.height) } }
            // Playlist -> playlist is the same component, so it would keep the old songs: rebuild it (same call, no blank frame)
            function show(): void { const c = stage.map[MusicStore.page] ?? cHome; if (sourceComponent === c) { active = false; active = true } else sourceComponent = c }
            Component.onCompleted: show()
        }
        // Back / forward lands where you were scrolled, not at the top
        property var scrolled: ({})
        property int shownAt: 0
        Connections { target: MusicStore
            function onAtChanged() {
                const it = page.item
                if (it && it.contentY !== undefined) { const m = stage.scrolled; m[stage.shownAt] = it.contentY - (it.originY ?? 0); stage.scrolled = m }
                stage.shownAt = MusicStore.at
                page.show()
                restore.restart()
            } }
        // tried every frame or two until the page is tall enough (a saved page is there at once: no jump from the top)
        Timer { id: restore; interval: 16; repeat: true; property int tries: 0
            onRunningChanged: if (running) tries = 0
            onTriggered: {
                const it = page.item; const y = stage.scrolled[MusicStore.at]
                if (!it || it.contentY === undefined || !(y > 0)) { stop(); return }
                it.contentY = Math.min((it.originY ?? 0) + y, (it.originY ?? 0) + Math.max(0, it.contentHeight - it.height))
                if (Math.abs(it.contentY - (it.originY ?? 0) - y) < 1 || ++tries > 25) stop()
            } }
    }

    QueueSheet { z: 30 }

    Player2 {
        id: bar
        x: 8; width: parent.width - 16
        y: parent.height - height - 8
        onOpenImmersive: root.openImmersive()
    }
}
