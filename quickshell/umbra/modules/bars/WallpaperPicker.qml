pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs
import qs.services
import qs.modules.common

// The wallpaper picker, over the whole screen: the wallpaper, a little darker, with an endless row of leaning slices in the
// middle (WallpaperSlices) and a toolbar of clear glass above it (WallpaperBar). Its Online side finds new ones
// (WallpaperOnline). Typing searches; arrows browse; Enter or a click on the middle one applies it. How it looks is set in
// Settings > Look > Wallpaper.
// `ipc call wallpaper toggle|open|online|close|random|next|prev|folder NAME|set PATH`.
Scope {
    id: root

    property bool open: false
    property bool online: false
    property string query: ""
    property string folder: ""           // only this folder of the wallpapers (a theme's own), until the picker closes
    property var colours: []
    property string tone: ""             // dark or light
    property string only: ""             // favourites, videos or history
    property int least: 0                // px wide
    property string netSort: "popular"
    readonly property string sort: WallpaperState.sortMode
    readonly property bool filtered: tone !== "" || least > 0 || (!online && only !== "")

    readonly property var options: WallpaperState.options
    readonly property var colorNames: ["Red", "Orange", "Yellow", "Green", "Teal", "Blue", "Purple", "Pink", "Monochrome"]
    // the colours lean towards the theme's accent, so they belong to it
    readonly property var hues: {
        const pure = { Red: "#ff5d5d", Orange: "#ffa14d", Yellow: "#f5d547", Green: "#5fce7b", Teal: "#35c9c1", Blue: "#5b9df5", Purple: "#a77bf0", Pink: "#ff7eb6", Monochrome: "#b5b5b9" }, out = {}
        for (const k in pure) out[k] = Qt.tint(pure[k], Qt.alpha(BarStyle.accent, 0.36))
        return out
    }
    // milk glass and light schemes stay out of here: white words over any picture need a dark ground
    readonly property color ground: BarStyle.deep(WallustTheme.rawBackground, 0.075)

    // ---- what is listed
    readonly property var pool: {
        if (root.online) return WallpaperOnline.list.filter(i => root.tone === "" || i.file === "" || (root.tone === "dark") === (i.light < 42))
        const all = WallpaperState.items, q = root.query.trim().toLowerCase(), fav = WallpaperState.favourites
        return (root.only === "history" ? WallpaperState.history.map(p => all.find(i => i.path === p)).filter(i => i) : all).filter(i =>
            (q === "" || root.words(i).includes(q)) && (root.folder === "" || i.path.includes("/" + root.folder + "/"))
            && (root.tone === "" || (root.tone === "dark") === (i.light < 42)) && (i.w ?? 0) >= root.least
            && (root.only !== "favourites" || fav.includes(i.path)) && (root.only !== "videos" || i.video))
    }
    function words(i: var): string { return (i.name.replace(/[-_]+/g, " ") + " " + i.name + " " + root.place(i)).toLowerCase() }
    function place(i: var): string { return i.path.replace(WallpaperState.dir + "/", "").split("/").slice(0, -1).join(" / ") }
    function has(i: var, c: string): bool { return root.options.match === "main" ? i.color === c : (i.cs ?? [i.color]).includes(c) }
    readonly property var counts: { const out = {}; if (root.open && !root.online) for (const c of root.colorNames) out[c] = root.pool.filter(i => root.has(i, c)).length; return out }
    readonly property var view: {
        if (root.online) return root.pool
        const list = root.colours.length === 0 ? root.pool : root.pool.filter(i => root.colours.some(c => root.has(i, c)))
        if (root.only === "history") return list
        const m = root.sort, by = (a, b) => a.name.localeCompare(b.name), rank = c => { const k = root.colorNames.indexOf(c); return k < 0 ? 99 : k }
        return list.slice().sort(m === "name" ? by : m === "newest" ? (a, b) => (b.mtime ?? 0) - (a.mtime ?? 0) || by(a, b)
            : m === "size" ? (a, b) => (b.w ?? 0) * (b.h ?? 0) - (a.w ?? 0) * (a.h ?? 0) || by(a, b)
            : (a, b) => rank(a.color) - rank(b.color) || (a.light ?? 50) - (b.light ?? 50) || by(a, b))
    }

    // ---- where we are: `index` has no end in either direction (see WallpaperSlices)
    property int index: 0
    property bool glide: true
    property bool fast: false
    property double lastMove: 0
    property real pos: index
    Behavior on pos { enabled: root.glide; NumberAnimation { duration: root.fast ? BarStyle.motionFast : BarStyle.motionSlow; easing.type: Easing.OutCubic } }
    property string focused: ""
    function mod(a: int, b: int): int { return b > 0 ? (a % b + b) % b : 0 }
    readonly property var item: view.length > 0 ? view[mod(index, view.length)] : null
    function jump(i: int): void { root.glide = false; root.index = i; root.pos = Qt.binding(() => root.index); root.glide = true; root.mark() }
    // once it rests on one, that one is loaded in full, so Enter shows it at once
    readonly property string resting: root.open && root.item && !root.item.video && (!root.online || root.item.have) ? root.item.path : ""
    onRestingChanged: { WallpaperState.ahead = ""; if (resting !== "") rest.restart(); else rest.stop() }
    Timer { id: rest; interval: 200; onTriggered: WallpaperState.ahead = root.resting }
    function mark(): void { root.focused = root.item?.path ?? "" }
    function move(by: int): void {
        if (root.view.length < 2) return
        const now = Date.now()
        root.fast = now - root.lastMove < 240
        root.lastMove = now
        root.index += by
        root.mark()
        if (root.online && root.mod(root.index, root.view.length) > root.view.length - 9) WallpaperOnline.next()
    }
    // the list grew or was read again: stay on the same picture
    onViewChanged: { const at = root.focused === "" ? -1 : root.view.findIndex(i => i.path === root.focused); if (at !== root.mod(root.index, root.view.length)) root.jump(Math.max(0, at)) }

    // ---- what the toolbar and the keys do
    function start(): void { root.jump(0); if (root.online) ask.restart() }      // another question, from its first answer
    onQueryChanged: if (root.open) { root.jump(0); if (root.online) { WallpaperOnline.loading = true; wait.restart() } }
    onFolderChanged: root.jump(0)
    // the one in the middle and its neighbours, sharp
    readonly property var around: { const n = view.length; return online && open && n > 0 ? [0, 1, -1, 2, -2, 3, 4, -3, -4].slice(0, 1 + 2 * WallpaperOnline.ahead).map(d => view[mod(index + d, n)]).filter((i, k, a) => a.indexOf(i) === k) : [] }
    onAroundChanged: if (online && open) WallpaperOnline.look(around)
    Timer { id: wait; interval: 450; onTriggered: ask.restart() }
    Timer { id: ask; interval: 1; onTriggered: if (root.open && root.online) { wait.stop(); WallpaperOnline.search(root.query, root.colours, root.least, root.netSort) } }
    function set(key: string, v: var): void {
        if (key === "sort") { WallpaperState.sortMode = v; WallpaperState.save() } else root[key] = v
        root.jump(0)
        if (root.online && key !== "tone") ask.restart()
    }
    function pickColour(c: string): void { root.colours = root.colours.includes(c) ? root.colours.filter(k => k !== c) : root.colours.concat([c]); root.start() }
    function stepColour(by: int): void {
        const all = [""].concat(root.colorNames), at = root.colours.length === 1 ? all.indexOf(root.colours[0]) : 0, c = all[root.mod(at + by, all.length)]
        root.colours = c === "" ? [] : [c]
        root.start()
    }
    function clear(): void { root.colours = []; root.tone = ""; root.only = ""; root.least = 0; root.folder = ""; root.cleared(); root.start() }
    signal cleared()
    function side(net: bool): void {
        if (net === root.online) return
        root.online = net; root.colours = []; root.cleared()
        if (net) root.start(); else { WallpaperOnline.stop(); root.home() }
    }
    function home(): void { root.jump(Math.max(0, root.view.findIndex(i => i.path === WallpaperState.current))) }
    function settings(): void { root.close(); BarState.settingsPage("Wallpaper") }

    function show(): void {
        if (NiriService.inOverview || GlobalStates.screenLocked) return
        BarState.closeAll(); GlobalStates.settingsOpen = false
        WallpaperState.refresh()
        root.online = false; root.query = ""; root.folder = ""; root.colours = []; root.tone = ""; root.only = ""; root.least = 0
        root.cleared()
        root.home()
        root.open = true
    }
    function close(): void { root.open = false }
    onOpenChanged: { WallpaperState.picking = root.open; if (!root.open) WallpaperOnline.stop() }
    Connections { target: BarState; function onCloseOverlays() { root.open = false } }
    function toggle(): void { if (root.open) root.close(); else root.show() }
    function use(ox: real, oy: real): void {
        const it = root.item
        if (!it) return
        if (root.online && !it.have) { WallpaperOnline.error = ""; WallpaperOnline.fetch(it); return }
        WallpaperState.apply(it.path, "", ox, oy)
        root.close()
    }
    Connections { target: WallpaperOnline; function onGot(path) { WallpaperState.refresh(); if (root.open) { WallpaperState.apply(path, "", 0.5, 0.5); root.close() } } }

    // For keybinds and scripts.
    function step(by: int): void {
        const all = WallpaperState.items
        if (all.length === 0) return
        const at = all.findIndex(i => i.path === WallpaperState.current)
        WallpaperState.apply(all[root.mod(Math.max(0, at) + by, all.length)].path, "", 0.5, 0.5)
    }
    function random(): void {
        const pool = WallpaperState.items.filter(i => i.path !== WallpaperState.current)
        if (pool.length > 0) WallpaperState.apply(pool[Math.floor(Math.random() * pool.length)].path, "", Math.random(), Math.random())
    }
    IpcHandler {
        target: "wallpaper"
        function toggle(): void { root.toggle() }
        function open(): void { if (!root.open) root.show() }
        function online(): void { if (!root.open) root.show(); if (root.open) root.side(true) }
        function close(): void { root.close() }
        function folder(name: string): void { if (!root.open) root.show(); root.folder = name }
        function random(): void { if (WallpaperState.items.length === 0) WallpaperState.refresh(); root.random() }
        function next(): void { root.step(1) }
        function set(path: string): void { WallpaperState.apply(path, "", 0.5, 0.5) }     // from Eclipse
        function prev(): void { root.step(-1) }
    }
    Component.onCompleted: WallpaperState.refresh()

    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: win
            required property var modelData
            readonly property bool mine: Quickshell.screens.length < 2 || win.modelData.name === NiriService.currentOutput

            property real shown: root.open ? 1 : 0
            Behavior on shown { NumberAnimation { duration: BarStyle.motionNormal; easing.type: root.open ? Easing.OutCubic : Easing.InCubic } }

            screen: modelData
            visible: win.mine && (root.open || win.shown > 0.001)
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            anchors { left: true; right: true; top: true; bottom: true }
            WlrLayershell.namespace: "quickshell:umbra-wallpaper"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: root.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

            // ---- the wallpaper itself, not the windows on it: it can be seen changing, too
            Loader {
                anchors.fill: parent
                active: win.visible
                opacity: win.shown
                sourceComponent: Item {
                    readonly property string url: WallpaperState.still === "" ? "" : "file://" + WallpaperState.still
                    WallpaperStage { anchors.fill: parent; source: parent.url; visible: !soft.visible }
                    // softened once and kept
                    Image {
                        id: soft
                        anchors.fill: parent
                        visible: root.options.glass === "frosted" && status === Image.Ready
                        source: root.options.glass === "frosted" ? parent.url : ""
                        fillMode: Image.PreserveAspectCrop; asynchronous: true; retainWhileLoading: true; sourceSize.height: 360
                        layer.enabled: true
                        layer.effect: MultiEffect { blurEnabled: true; blur: 1; blurMax: 40; autoPaddingEnabled: false }
                    }
                }
            }
            Rectangle {
                anchors.fill: parent; color: root.ground
                readonly property real dark: Math.max(0, Math.min(90, root.options.dark ?? 25)) / 100
                opacity: win.shown * (root.options.glass === "dark" ? 1 - (1 - dark) / 3 : dark)
            }
            property real wheel: 0
            MouseArea {
                anchors.fill: parent
                onClicked: { if (bar.menu) bar.menu = false; else root.close() }
                onWheel: e => {
                    win.wheel += Math.abs(e.angleDelta.x) > Math.abs(e.angleDelta.y) ? e.angleDelta.x : e.angleDelta.y
                    while (Math.abs(win.wheel) >= 120) { root.move(win.wheel > 0 ? -1 : 1); win.wheel -= win.wheel > 0 ? 120 : -120 }
                }
            }

            Loader {
                anchors.fill: parent
                active: win.visible
                sourceComponent: WallpaperSlices {
                    list: root.view; index: root.index; pos: root.pos; shown: win.shown; ground: root.ground
                    size: root.options.size ?? "medium"
                    stars: !root.online
                    urlOf: i => root.online ? (f => f ? "file://" + f : "")(WallpaperOnline.sharp[i.id] ?? i.file) : WallpaperState.thumbUrl(i.path)
                    noteOf: i => root.online ? (WallpaperOnline.getting === i.id ? "Downloading, " + WallpaperOnline.progress + " %" : [i.site, i.w + " × " + i.h, i.likes > 0 ? i.likes.toLocaleString(Qt.locale("en_GB"), "f", 0) + " likes" : "", i.have ? "in your library" : ""].filter(s => s).join(", "))
                        : [root.place(i), i.w > 0 ? i.w + " × " + i.h : "", i.path === WallpaperState.current ? "in use" : ""].filter(s => s).join(", ")
                    onGo: k => root.move(k - root.index)
                    onUse: (x, y) => root.use(x, y)
                    onAway: if (bar.menu) bar.menu = false; else root.close()
                }
            }

            // ---- nothing to show, or it went wrong
            Column {
                anchors.centerIn: parent
                spacing: 14
                readonly property string trouble: root.online ? WallpaperOnline.error : ""
                visible: root.open && (root.view.length === 0)
                BarText {
                    anchors.horizontalCenter: parent.horizontalCenter; color: "#ffffff"; font.pixelSize: BarStyle.px(18)
                    text: parent.trouble === "offline" ? "No connection. Your library still works." : parent.trouble === "busy" ? "Wallhaven needs a short break. Try again in a minute."
                        : parent.trouble !== "" ? "The site didn't answer." : (root.online ? WallpaperOnline.loading : WallpaperState.loading && WallpaperState.items.length === 0) ? "Looking for wallpapers…" : "Nothing matches"
                }
                BarButton {
                    id: way
                    readonly property bool wrong: parent.trouble !== ""
                    anchors.horizontalCenter: parent.horizontalCenter
                    visible: wrong || !(root.online ? WallpaperOnline.loading : WallpaperState.loading)
                    tone: "filled"; height: 38; width: wayText.implicitWidth + 36
                    onTapped: if (wrong) WallpaperOnline.again(); else root.clear()
                    BarText { id: wayText; anchors.centerIn: parent; text: way.wrong ? "Try again" : "Clear search and filters"; color: way.ink; font.weight: Font.DemiBold }
                }
            }

            WallpaperBar {
                id: bar
                picker: root
                y: Math.round(win.height * 0.07); width: win.width
                opacity: win.shown
                onKey: event => {
                    const ctrl = event.modifiers & Qt.ControlModifier
                    event.accepted = true
                    if (event.key === Qt.Key_Escape) { if (bar.menu) bar.menu = false; else if (root.query !== "") bar.field.clear(); else root.close() }
                    else if (event.key === Qt.Key_Left) root.move(ctrl ? -5 : -1)
                    else if (event.key === Qt.Key_Right) root.move(ctrl ? 5 : 1)
                    else if (event.key === Qt.Key_PageUp) root.move(-5)
                    else if (event.key === Qt.Key_PageDown) root.move(5)
                    else if (event.key === Qt.Key_Home) root.jump(0)
                    else if (event.key === Qt.Key_End) root.jump(root.view.length - 1)
                    else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) root.use(0.5, 0.5)
                    else if (event.key === Qt.Key_Tab) root.stepColour(1)
                    else if (event.key === Qt.Key_Backtab) root.stepColour(-1)
                    else if (ctrl && event.key === Qt.Key_F) { if (root.item && !root.online) WallpaperState.toggleFavourite(root.item.path) }
                    else if (ctrl && event.key === Qt.Key_S) {
                        const all = root.online ? ["popular", "newest", "random"] : WallpaperState.sortModes
                        root.set(root.online ? "netSort" : "sort", all[(all.indexOf(root.online ? root.netSort : root.sort) + 1) % all.length])
                    }
                    else if (ctrl && event.key === Qt.Key_R) root.random()
                    else if (ctrl && event.key === Qt.Key_O) root.side(!root.online)
                    else event.accepted = false
                }
                Connections { target: root; function onCleared() { bar.field.clear(); bar.menu = false } }
            }
            onVisibleChanged: if (visible) bar.field.forceActiveFocus()

            GlassPane {
                anchors.horizontalCenter: parent.horizontalCenter
                y: win.height - height - Math.round(win.height * 0.045)
                width: hint.width + 32; height: 38; radius: BarStyle.radiusMedium
                color: Qt.alpha(root.ground, root.options.glass === "dark" ? 0.94 : 0.5)
                opacity: win.shown
                visible: root.view.length > 0
                BarText {
                    id: hint
                    anchors.centerIn: parent; color: "#f3f1f4"; font.pixelSize: BarStyle.px(13)
                    text: (WallpaperOnline.error !== "" && root.online ? "Couldn't load that. " : "") + (root.mod(root.index, root.view.length) + 1) + " of " + root.view.length + (root.online && WallpaperOnline.more ? "+" : "") + (root.online ? "" : ", by " + root.sort)
                        + (win.width < 1000 ? "" : "      Type to search      ← → browse      Enter " + (root.online && !root.item?.have ? "download and use" : "use it") + "      Ctrl:  " + (root.online ? "" : "F favourite   ") + "S sort   R random   O " + (root.online ? "library" : "online") + "      Esc close")
                }
            }
        }
    }
}
