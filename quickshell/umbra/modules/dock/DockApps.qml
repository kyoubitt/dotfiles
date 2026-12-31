pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs
import qs.services

// What stands in the dock: the open apps, in the order they were opened or were dragged into.
Singleton {
    id: root
    property var keys: []
    property var apps: ({})                // key -> { key, entry, name, icon, windows }

    // One name for an app, whichever way it was written: the desktop entry's, or else the window's own
    function keyOf(id: string): string { return String(AppSearch.lookupDesktopEntry(id)?.id ?? id).toLowerCase().replace(/\.desktop$/, "") }
    function look(): void {
        const next = {}
        for (const w of [...(NiriService.windows ?? [])].sort((a, b) => a.id - b.id)) {
            const id = w.app_id ?? ""
            if (id === "" && !w.title) continue
            const shell = AppSearch.isShell(id), k = shell ? "shell:" + w.title : keyOf(id)
            if (!next[k]) next[k] = { key: k, entry: shell ? null : AppSearch.lookupDesktopEntry(id), name: AppSearch.windowName(id, w.title), icon: AppSearch.windowIcon(id, w.title), windows: [] }
            next[k].windows.push(w)
        }
        const now = keys.filter(k => next[k]).concat(Object.keys(next).filter(k => !keys.includes(k)))
        apps = next
        if (now.join("\n") !== keys.join("\n")) keys = now
    }
    Component.onCompleted: look()
    Connections { target: NiriService; function onWindowsChanged(): void { root.look() } }
    Connections { target: DesktopEntries.applications; function onValuesChanged(): void { soon.restart() } }
    Timer { id: soon; interval: 200; onTriggered: root.look() }

    // Unread messages by app
    readonly property var unread: {
        const n = {}
        for (const m of Notifications.list) { const k = String(m.appName ?? "").toLowerCase(); if (k !== "") n[k] = (n[k] ?? 0) + 1 }
        return n
    }
    function badge(app: var): int { return app ? unread[app.name.toLowerCase()] ?? unread[app.key] ?? 0 : 0 }

    function start(app: var): void { if (app?.entry) AppSearch.launchEntry(app.entry) }
    // A click: go to it, or on to its next window
    function press(app: var): void {
        const all = app?.windows ?? [], at = all.findIndex(w => w.is_focused)
        if (all.length === 0) return
        const last = NiriService.mruWindowIds.find(id => all.some(w => w.id === id))
        NiriService.focusWindow(at >= 0 ? all[(at + 1) % all.length].id : last ?? all[0].id)
    }

    IpcHandler {
        target: "dock"
        function list(): string { return root.keys.join("\n") }
        function launcher(): void { GlobalStates.searchOpen = !GlobalStates.searchOpen }
    }
}
