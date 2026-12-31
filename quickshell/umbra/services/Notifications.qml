pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Notifications
import qs
import qs.modules.common

// The messages programs send. New ones pop up for a while, and all of them are kept, on disk too, until they are cleared.
// An app that takes its message back (browsers and chat apps do, after a few seconds) only ends the pop-up.
Singleton {
    id: root

    property var list: []                   // oldest first; always a new array, so that a binding to it hears about changes
    property var popupList: []
    readonly property var popupApps: popupList.reduceRight((apps, m) => apps.includes(m.appName) ? apps : [...apps, m.appName], [])
    property int revision: 0
    property int unread: 0
    property bool silent: false
    readonly property bool hushed: silent || GameMode.quiet      // game mode is quiet too, without touching the switch
    readonly property int most: 200
    signal notify(message: var)

    readonly property bool reading: GlobalStates.barPopup?.kind === "notifications"
    readonly property var options: Config.options?.notifications ?? null

    Component { id: maker; NotificationMessage {} }

    function find(id: int): var { return list.find(m => m.notificationId === id) ?? null }
    function changed(): void { popupList = list.filter(m => m.popup); revision++ }

    // ---- coming in
    // Programs count from 1 again after a restart, while the saved ones have their numbers already.
    property int shift: 0
    // Twenty at once are fine and twenty a second after that; more than that is a program gone wrong.
    property real room: 20
    property double last: 0
    function flooded(): bool {
        const now = Date.now()
        room = Math.min(20, room + (now - last) / 50); last = now
        if (room < 1) return true
        room--
        return false
    }
    function howLong(n: Notification): int {
        if (n.expireTimeout >= 0) return n.expireTimeout
        return n.urgency === NotificationUrgency.Critical ? options?.timeoutCritical ?? 0 : n.urgency === NotificationUrgency.Low ? options?.timeoutLow ?? 5000 : options?.timeoutNormal ?? 7000
    }
    function take(n: Notification): void {
        const urgent = n.urgency === NotificationUrgency.Critical
        // niri says so for every picture it takes, and the shell's own tool has already
        if (n.appName === "niri" && /screenshot/i.test(n.summary + n.body)) return
        if (flooded() && !urgent) return
        n.tracked = true
        const m = maker.createObject(root, { notificationId: n.id + shift, notification: n, time: Date.now() })
        // while focusing or playing the urgent ones come through, and so does the one that says you are done
        const through = hushed && (n.appName === "Focus" || urgent && (Focus.on || GameMode.quiet))
        m.popup = through || !hushed && !reading
        const all = [...list, m]
        bury(all.splice(0, Math.max(0, all.length - most)))
        list = all; changed()
        const stay = m.popup ? howLong(n) : 0
        if (stay > 0) { m.timer.interval = stay; m.timer.start() }
        if (!hushed && (Config.options?.sounds?.notifications ?? false)) Audio.playSystemSound(urgent ? "dialog-warning" : "message-new-instant")
        if (!reading) unread++                          // muted ones count too: the bell shows them once it is on again
        notify(m); save()
    }
    NotificationServer {
        keepOnReload: false; persistenceSupported: true; imageSupported: true; actionsSupported: true
        bodySupported: true; bodyMarkupSupported: true; bodyHyperlinksSupported: true; bodyImagesSupported: true
        onNotification: n => root.take(n)
    }

    // ---- going away
    // Off the screen at once. The apps are told and the objects freed a few at a time, once the panels have let go of
    // their cards: a few hundred in one go would freeze the shell.
    property var leaving: []
    function bury(messages: var): void {
        for (const m of messages) { m.gone = true; m.timer.stop() }
        leaving = [...leaving, ...messages]
        if (!grave.running) { grave.interval = 300; grave.start() }
    }
    Timer {
        id: grave
        repeat: true
        onTriggered: {
            interval = 16
            for (const m of root.leaving.slice(0, 12)) { m.notification?.dismiss(); m.destroy() }
            root.leaving = root.leaving.slice(12)
            if (root.leaving.length === 0) stop()
        }
    }
    function discardNotification(id: int): void {
        const m = find(id)
        if (!m) return
        list = list.filter(o => o !== m); changed(); bury([m]); save()
    }
    function discardAllNotifications(): void { const all = list; list = []; changed(); bury(all); save() }
    function timeoutNotification(id: int): void { const m = find(id); if (m) { m.popup = false; m.timer.stop(); changed() } }
    function cancelTimeout(id: int): void { find(id)?.timer.stop() }
    function markAllRead(): void { unread = 0 }

    // ---- answering
    // keep: from the pop-up, where a press opens the message but leaves it in the panel
    function attemptInvokeAction(id: int, action: string, keep = false): void {
        const m = find(id), a = m?.notification?.actions.find(a => a.identifier === action)
        if (a) {
            const show = /\b(view|open|show|go|ver|abrir|mostrar|ir)\b/i.test(a.text), names = known(m.notification)
            a.invoke()
            if (show) open(names)
        }
        if (keep) timeoutNotification(id); else discardNotification(id)
    }
    // its app: the window if there is one, else it is started
    function openApp(n: Notification): void { open(known(n)) }
    function known(n: Notification): var {
        return { apps: [n.desktopEntry, n.appIcon.split("/").pop().replace(/\.(png|svg|jpe?g|webp)$/i, ""), n.appName].filter(s => s), title: n.summary }
    }
    function open(names: var): void {
        const apps = names.apps.map(s => s.toLowerCase()), words = [...apps, names.title.toLowerCase()].filter(s => s)
        const win = NiriService.windows.find(w => words.some(s => (w.app_id ?? "").toLowerCase().includes(s))) ?? NiriService.windows.find(w => words.some(s => (w.title ?? "").toLowerCase().includes(s)))
        if (win) return NiriService.focusWindow(win.id)
        for (const s of names.apps) { const entry = DesktopEntries.heuristicLookup(s); if (entry) return entry.execute() }
    }
    function ago(time: double, now: double): string {
        const then = new Date(time), minutes = Math.floor(Math.max(0, now - time) / 60000)
        if (minutes < 1) return "Now"
        if (then.toDateString() !== new Date(now).toDateString()) return minutes < 2880 && new Date(now - 86400000).toDateString() === then.toDateString() ? "Yesterday" : Qt.formatDate(then, "MMMM dd")
        return minutes < 60 ? minutes + "m" : Math.floor(minutes / 60) + "h"
    }

    // ---- the silent switch, which is also in the settings
    function toggleSilent(): void { silent = !silent }
    onSilentChanged: if (Config.ready && options.silent !== silent) Config.setNestedValue("notifications.silent", silent)
    readonly property bool wantSilent: options?.silent ?? false
    onWantSilentChanged: silent = wantSilent

    // ---- the file
    function ensureInitialized(): void {}               // naming the service starts it
    function save(): void { writing.restart() }
    Timer { id: writing; interval: 150; onTriggered: file.setText(JSON.stringify(root.list.map(m => m.words()), null, 2)) }
    FileView { id: file; path: Directories.notificationsPath; blockLoading: true; printErrors: false }
    Component.onCompleted: {
        let saved = []
        try { saved = JSON.parse(file.text() || "[]") } catch (e) { console.warn("[Notifications] the saved messages cannot be read:", e) }
        shift = saved.reduce((most, s) => Math.max(most, s.notificationId), 0)
        list = [...saved.map(s => maker.createObject(root, { notificationId: s.notificationId, time: s.time, said: s })), ...list]
        changed()
    }

    IpcHandler {
        target: "notifications"
        function test(): void {
            for (const [icon, title] of [["preferences-system", "First test"], ["applications-graphics", "Second test"], ["face-smile", "Third test"]])
                Quickshell.execDetached(["notify-send", "-h", "int:transient:1", "-a", "Umbra", "-i", icon, title, "This is how a message looks"])
        }
        function clearAll(): void { root.discardAllNotifications() }
        function toggleSilent(): void { root.toggleSilent() }
    }
}
