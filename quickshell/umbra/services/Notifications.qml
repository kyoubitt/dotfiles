pragma Singleton
pragma ComponentBehavior: Bound

import qs.modules.common
import qs
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Notifications
import qs.services

/**
 * Provides extra features not in Quickshell.Services.Notifications:
 *  - Persistent storage
 *  - Popup notifications, with timeout
 *  - Notification groups by app
 */
Singleton {
	id: root

    function _log(...args): void {
        if (Quickshell.env("QS_DEBUG") === "1") console.log(...args);
    }

    property bool _initialized: false
    component Notif: QtObject {
        id: wrapper
        required property int notificationId // Could just be `id` but it conflicts with the default prop in QtObject
        property Notification notification
        property list<var> actions: notification?.actions.map((action) => ({
            "identifier": action.identifier,
            "text": action.text,
        })) ?? []
        property bool popup: false
        property bool isTransient: notification?.hints.transient ?? false
        property string appIcon: notification?.appIcon ?? ""
        property string appName: notification?.appName ?? ""
        property string body: notification?.body ?? ""
        property string image: notification?.image ?? ""
        property string summary: notification?.summary ?? ""
        property double time
        property string urgency: notification ? root.urgencyName(notification.urgency) : "Normal"
        property Timer timer

        // An app that takes its message back (browsers and chat apps do, after a few seconds) only ends the pop-up: what
        // it said stays here until it is cleared. The words are written down before the live message goes.
        function keep(): void {
            const n = notification
            if (!n) return
            appIcon = n.appIcon; appName = n.appName; body = n.body; summary = n.summary
            image = String(n.image ?? "").startsWith("image://") ? "" : (n.image ?? "")     // a picture held by the live message goes with it
            urgency = root.urgencyName(n.urgency); isTransient = false; actions = []
            notification = null
        }
        property Connections closing: Connections {
            target: wrapper.notification
            function onClosed(reason): void { wrapper.keep(); if (wrapper.popup) root.timeoutNotification(wrapper.notificationId); else root.triggerListChange(); root.save() }
        }
    }

    function notifToJSON(notif) {
        return {
            "notificationId": notif.notificationId,
            "actions": notif.actions,
            "appIcon": notif.appIcon,
            "appName": notif.appName,
            "body": notif.body,
            "image": notif.image,
            "summary": notif.summary,
            "time": notif.time,
            "urgency": notif.urgency,
        }
    }
    function notifToString(notif) {
        return JSON.stringify(notifToJSON(notif), null, 2);
    }

    component NotifTimer: Timer {
        required property int notificationId
        interval: 7000
        running: true
        onTriggered: () => {
            const index = root.list.findIndex((notif) => notif.notificationId === notificationId);
            if (index === -1) {
                console.warn("[Notifications] Timer triggered for non-existent notification ID: " + notificationId);
                destroy()
                return
            }
            const notifObject = root.list[index];
            root._log("[Notifications] Timer triggered for ID: " + notificationId + ", transient: " + notifObject.isTransient);
            if (notifObject.isTransient) root.discardNotification(notificationId);
            else root.timeoutNotification(notificationId);
            destroy()
        }
    }

    // Estado de silencio / "No molestar" - synced with config
    property bool silent: false
    readonly property bool hushed: silent || GameMode.quiet      // game mode is quiet too, without touching the switch
    
    function toggleSilent(): void {
        silent = !silent
    }
    
    Connections {
        target: Config
        function onOptionsChanged() {
            const configSilent = Config.options?.notifications?.silent ?? false
            if (root.silent !== configSilent) {
                root.silent = configSilent
            }
        }
    }
    
    onSilentChanged: {
        if (Config.ready) {
            const configSilent = Config.options?.notifications?.silent ?? false
            if (configSilent !== silent) {
                Config.setNestedValue("notifications.silent", silent)
            }
        }
    }
    property int unread: 0
    // Plain counters for the UI: `list` is edited in place, which never notifies a `.length` binding.
    property int count: 0
    property int revision: 0
    property var filePath: Directories.notificationsPath
    property list<Notif> list: []
    // Hard cap on retained history - each entry is a live QtObject that
    // stays parented to this singleton for the shell's whole lifetime, so
    // an unbounded list here is an unbounded leak over a long session.
    readonly property int maxHistory: 200
    // Cached lists - updated via debounce timer
    property var popupList: []
    property var _cachedGroupsByAppName: ({})
    property var _cachedPopupGroupsByAppName: ({})
    property var _cachedAppNameList: []
    property var _cachedPopupAppNameList: []
    property bool _groupsDirty: true
    
    property bool popupInhibited: (GlobalStates?.sidebarRightOpen ?? false) || (GlobalStates?.barPopup?.kind === "notifications") || hushed
    property var latestTimeForApp: ({})
    
    // Debounce timer for group updates - 100ms is sufficient for responsive UI
    Timer {
        id: groupUpdateTimer
        interval: 100
        onTriggered: root._updateGroups()
    }
    Component {
        id: notifComponent
        Notif {}
    }
    Component {
        id: notifTimerComponent
        NotifTimer {}
    }

    function stringifyList(list) {
        return JSON.stringify(list.map((notif) => notifToJSON(notif)), null, 2);
    }
    
    onListChanged: {
        root.count = root.list.length
        root.revision++
        root._groupsDirty = true
        groupUpdateTimer.restart()
    }
    
    function _updateGroups() {
        if (!_groupsDirty) return
        _groupsDirty = false
        
        // Update popupList
        root.popupList = root.list.filter((notif) => notif.popup)
        
        // Update latest time for each app
        const newLatestTime = {}
        root.list.forEach((notif) => {
            if (!newLatestTime[notif.appName] || notif.time > newLatestTime[notif.appName]) {
                newLatestTime[notif.appName] = notif.time
            }
        })
        root.latestTimeForApp = newLatestTime
        
        // Update groups
        root._cachedGroupsByAppName = _groupsForListOptimized(root.list)
        root._cachedPopupGroupsByAppName = _groupsForListOptimized(root.popupList)
        root._cachedAppNameList = _appNameListForGroups(root._cachedGroupsByAppName)
        root._cachedPopupAppNameList = _appNameListForGroups(root._cachedPopupGroupsByAppName)
    }
    
    function _groupsForListOptimized(list) {
        const groups = {}
        for (let i = 0; i < list.length; i++) {
            const notif = list[i]
            const appName = notif.appName
            if (!groups[appName]) {
                groups[appName] = {
                    appName: appName,
                    appIcon: notif.appIcon,
                    notifications: [],
                    time: 0,
                    hasCritical: false  // Pre-calculate hasCritical
                }
            }
            groups[appName].notifications.push(notif)
            groups[appName].time = root.latestTimeForApp[appName] || notif.time
            // Check critical urgency
            if (String(notif.urgency).toLowerCase() === "critical") {
                groups[appName].hasCritical = true
            }
        }
        return groups
    }
    
    function _appNameListForGroups(groups) {
        return Object.keys(groups).sort((a, b) => groups[b].time - groups[a].time)
    }

    // Public API - use cached values
    // App names whose group has at least one notification matching the query, in the order of appNameList.
    function appNamesMatching(query): var {
        const needle = String(query ?? "").trim().toLowerCase()
        if (needle.length === 0) return root.appNameList
        const groups = root.groupsByAppName
        return root.appNameList.filter(appName => {
            if (appName.toLowerCase().includes(needle)) return true
            const notifications = groups[appName]?.notifications ?? []
            return notifications.some(notif => (notif.summary ?? "").toLowerCase().includes(needle) || (notif.body ?? "").toLowerCase().includes(needle))
        })
    }

    property var groupsByAppName: _cachedGroupsByAppName
    property var popupGroupsByAppName: _cachedPopupGroupsByAppName
    property var appNameList: _cachedAppNameList
    property var popupAppNameList: _cachedPopupAppNameList

    // Rate limiting sencillo para evitar spam de notificaciones
    property double _lastIngressSec: 0
    property int _ingressCountThisSec: 0
    property int maxIngressPerSecond: 20

    // Quickshell's notification IDs starts at 1 on each run, while saved notifications
    // can already contain higher IDs. This is for avoiding id collisions
    property int idOffset
    signal initDone();
    signal notify(notification: var);
    signal discard(id: int);
    signal discardAll();
    signal timeout(id: var);

    function _nowSec() {
        return Date.now() / 1000.0;
    }

    function _ingressAllowed(notification) {
        const t = _nowSec();
        if (t - _lastIngressSec >= 1.0) {
            _lastIngressSec = t;
            _ingressCountThisSec = 0;
        }
        _ingressCountThisSec += 1;

        if (notification.urgency === NotificationUrgency.Critical)
            return true;

        return _ingressCountThisSec <= maxIngressPerSecond;
    }

    // the urgency is a number: its own toString() gives "2", not "Critical"
    function urgencyName(u): string {
        return u === NotificationUrgency.Critical ? "Critical" : u === NotificationUrgency.Low ? "Low" : "Normal";
    }

    function _timeoutForNotification(notification) {
        const ignoreApp = Config.options?.notifications?.ignoreAppTimeout ?? false;
        
        // 1) La app define un timeout explícito (> 0): respetarlo solo si no ignoramos
        if (!ignoreApp && notification.expireTimeout > 0) {
            return notification.expireTimeout;
        }

        // 2) expireTimeout == 0 => "no expira" según spec freedesktop (solo si no ignoramos)
        if (!ignoreApp && notification.expireTimeout === 0) {
            return 0;
        }

        // 3) Usar defaults por urgencia
        const urgencyStr = root.urgencyName(notification.urgency);

        if (urgencyStr === "Low") {
            return Config.options?.notifications?.timeoutLow ?? 5000;
        } else if (urgencyStr === "Critical") {
            // Por defecto críticas quedan pegadas (0 = nunca auto-ocultar)
            return Config.options?.notifications?.timeoutCritical ?? 0;
        }

        // Normal / desconocida
        return Config.options?.notifications?.timeoutNormal ?? 7000;
    }

	NotificationServer {
        id: notifServer
        // actionIconsSupported: true
        actionsSupported: true
        bodyHyperlinksSupported: true
        bodyImagesSupported: true
        bodyMarkupSupported: true
        bodySupported: true
        imageSupported: true
        keepOnReload: false
        persistenceSupported: true

        onNotification: (notification) => {
            // Filter out niri screenshot notifications (TaskView preview captures)
            if (notification.appName === "niri" && 
                (notification.summary?.toLowerCase().includes("screenshot") || 
                 notification.body?.toLowerCase().includes("screenshot"))) {
                return;
            }
            
            if (!_ingressAllowed(notification)) {
                return;
            }

            notification.tracked = true
            const newNotifObject = notifComponent.createObject(root, {
                "notificationId": notification.id + root.idOffset,
                "notification": notification,
                "time": Date.now(),
            });
			root.list = [...root.list, newNotifObject];
            while (root.list.length > root.maxHistory) {
                const evicted = root.list.shift();
                evicted?.timer?.stop();
                evicted?.destroy();
            }

            // Sonido de notificación opcional
            if ((Config.options?.sounds?.notifications ?? false) && !root.hushed) {
                var soundName = "message-new-instant";
                if (notification.urgency === NotificationUrgency.Critical) {
                    soundName = "dialog-warning";
                }
                Audio.playSystemSound(soundName);
            }

            // Popup
            // while focusing or playing the urgent ones come through, and so does the one that says you are done
            const through = root.hushed && (((Focus.on || GameMode.quiet) && notification.urgency === NotificationUrgency.Critical) || notification.appName === "Focus");
            if (!root.popupInhibited || through) {
                newNotifObject.popup = true;
                // on screen at once; the grouping for the lists can wait for the timer
                root.popupList = [...root.popupList.filter(n => n && n.popup), newNotifObject];

                const timeout = _timeoutForNotification(notification);
                if (timeout !== 0) {
                    newNotifObject.timer = notifTimerComponent.createObject(root, {
                        "notificationId": newNotifObject.notificationId,
                        "interval": timeout,
                    });
                }

            }
            // muted ones count too: the bell shows them once it is on again
            if (GlobalStates?.barPopup?.kind !== "notifications") root.unread++;
            root.notify(newNotifObject);
            // console.log(notifToString(newNotifObject));
            notifFileView.setText(stringifyList(root.list));
        }
    }

    function save(): void { notifFileView.setText(stringifyList(root.list)) }

    function markAllRead() {
        root.unread = 0;
    }

    function discardNotification(id) {
        console.log("[Notifications] Discarding notification with ID: " + id);
        const index = root.list.findIndex((notif) => notif.notificationId === id);
        const notifServerIndex = notifServer.trackedNotifications.values.findIndex((notif) => notif.id + root.idOffset === id);
        if (index !== -1) {
            const [removed] = root.list.splice(index, 1);
            notifFileView.setText(stringifyList(root.list));
            triggerListChange()
            removed?.timer?.stop();
            removed?.destroy();
        }
        if (notifServerIndex !== -1) {
            notifServer.trackedNotifications.values[notifServerIndex].dismiss()
        }
        root.discard(id); // Emit signal
    }

    // Notification appName ("Spotify") and compositor appId ("spotify-launcher")
    // rarely match verbatim; compare on alphanumerics only.
    function _normalizeAppKey(name): string {
        return String(name ?? "").toLowerCase().replace(/[^a-z0-9]/g, "")
    }

    // Clearing is instant on screen; the destroying and the D-Bus "closed" replies (one each) trickle out
    // in small batches so a few hundred notifications never freeze the shell.
    property var _cleanup: []
    Timer { id: cleanupDelay; interval: 300; onTriggered: cleanupTimer.restart() }
    Timer {
        id: cleanupTimer
        interval: 16; repeat: true
        onTriggered: {
            for (let i = 0; i < 12 && root._cleanup.length > 0; i++) {
                const job = root._cleanup.pop()
                try { job() } catch (e) {}
            }
            if (root._cleanup.length === 0) cleanupTimer.stop()
        }
    }
    function discardAllNotifications() {
        const removed = root.list;
        root.list = []
        triggerListChange()
        notifFileView.setText(stringifyList(root.list));
        const jobs = []
        removed.forEach((notif) => { notif?.timer?.stop(); jobs.push(() => notif?.destroy()) })
        notifServer.trackedNotifications.values.slice().forEach((notif) => { jobs.push(() => notif.dismiss()) })
        root._cleanup = root._cleanup.concat(jobs)
        cleanupDelay.restart()      // after the panels have dropped their cards, so none reads a destroyed notification
        root.discardAll();
    }

    function cancelTimeout(id) {
        const index = root.list.findIndex((notif) => notif.notificationId === id);
        if (index !== -1 && root.list[index] != null && root.list[index].timer != null) {
            root.list[index].timer.stop();
        }
    }

    function timeoutNotification(id) {
        const index = root.list.findIndex((notif) => notif.notificationId === id);
        if (root.list[index] != null)
            root.list[index].popup = false;
        triggerListChange();
        root.timeout(id);
    }

    function timeoutAll() {
        root.popupList.forEach((notif) => {
            root.timeout(notif.notificationId);
        })
        root.popupList.forEach((notif) => {
            notif.popup = false;
        });
        triggerListChange();
    }

    function _isViewLikeAction(text): bool {
        const t = String(text ?? "").toLowerCase();
        return t === "view" || t === "open" || t === "show" || t === "go" ||
               t === "ver" || t === "abrir" || t === "mostrar" || t === "ir" ||
               t.includes("view") || t.includes("open") || t.includes("show") ||
               t.includes("abrir") || t.includes("ver") || t.includes("mostrar");
    }

    function _focusOrLaunchFromNotifServerNotif(notifServerNotif): void {
        if (!notifServerNotif) return;

        const appName = String(notifServerNotif.appName ?? "");
        const appIcon = String(notifServerNotif.appIcon ?? "");
        const summary = String(notifServerNotif.summary ?? "");

        const patterns = [appIcon, appName, summary]
            .filter(s => s && s.length > 0)
            .map(s => s.toLowerCase());

        if (CompositorService.isNiri) {
            for (const w of (NiriService.windows ?? [])) {
                const wAppId = String(w.app_id ?? "").toLowerCase();
                const wTitle = String(w.title ?? "").toLowerCase();
                if (patterns.some(p => wAppId.includes(p) || wTitle.includes(p))) {
                    NiriService.focusWindow(w.id);
                    return;
                }
            }
        }

        for (const tl of (ToplevelManager.toplevels?.values ?? [])) {
            const tlAppId = String(tl.appId ?? "").toLowerCase();
            const tlTitle = String(tl.title ?? "").toLowerCase();
            if (patterns.some(p => tlAppId.includes(p) || tlTitle.includes(p))) {
                if (tl.activate) tl.activate();
                return;
            }
        }

        const lookupKeys = [appIcon, appName]
            .filter(s => s && s.length > 0);
        for (const key of lookupKeys) {
            const de = DesktopEntries.heuristicLookup(key);
            if (de) {
                de.execute();
                return;
            }
        }

        if (appIcon && appIcon.length > 0) {
            const cmd = "/usr/bin/gtk-launch \"" + appIcon + "\" || \"" + appIcon + "\"";
            Quickshell.execDetached(["/usr/bin/bash", "-lc", cmd]);
        }
    }

    // keep: from the pop-up, where a press opens the message but leaves it in the panel
    function attemptInvokeAction(id, notifIdentifier, keep = false) {
        console.log("[Notifications] Attempting to invoke action with identifier: " + notifIdentifier + " for notification ID: " + id);
        const notifServerIndex = notifServer.trackedNotifications.values.findIndex((notif) => notif.id + root.idOffset === id);
        console.log("Notification server index: " + notifServerIndex);
        if (notifServerIndex !== -1) {
            const notifServerNotif = notifServer.trackedNotifications.values[notifServerIndex];
            const action = notifServerNotif.actions.find((action) => action.identifier === notifIdentifier);
            // console.log("Action found: " + JSON.stringify(action));
            action?.invoke()

            if (root._isViewLikeAction(action?.text)) {
                root._focusOrLaunchFromNotifServerNotif(notifServerNotif)
            }
        } 
        else {
            console.log("Notification not found in server: " + id)
        }
        if (keep) root.timeoutNotification(id); else root.discardNotification(id);
    }

    function triggerListChange() {
        root.count = root.list.length
        root.revision++
        root._groupsDirty = true
        root._updateGroups()
    }

    function refresh() {
        notifFileView.reload()
    }

    function ensureInitialized(): void {
        if (root._initialized)
            return;
        root._initialized = true;
        root.refresh()
    }

    // Enviar algunas notificaciones de prueba para previsualizar posición/sonido
    function sendTestNotifications() {
        const tests = [
            {
                summary: "Notification Position Test",
                body: "ii test notification 1 of 3 ~ Hi there!",
                icon: "preferences-system"
            },
            {
                summary: "Second Test",
                body: "ii notification 2 of 3 ~ Check it out!",
                icon: "applications-graphics"
            },
            {
                summary: "Third Test",
                body: "ii notification 3 of 3 ~ Enjoy!",
                icon: "face-smile"
            }
        ];

        for (let i = 0; i < tests.length; ++i) {
            const t = tests[i];
            Quickshell.execDetached([
                "/usr/bin/notify-send",
                "-h", "int:transient:1",
                "-a", "Quickshell ii",
                "-i", t.icon,
                t.summary,
                t.body,
            ]);
        }
    }

    IpcHandler {
        target: "notifications"

        function test(): void {
            root.sendTestNotifications()
        }

        function clearAll(): void {
            root.discardAllNotifications()
        }

        function toggleSilent(): void {
            root.silent = !root.silent
        }
    }

    Component.onCompleted: {
        // Lazy: load persistent notifications only when a UI needs them.
        // Initialize silent from config
        silent = Config.options?.notifications?.silent ?? false
    }

    FileView {
        id: notifFileView
        path: Qt.resolvedUrl(filePath)
        onLoaded: {
            const fileContents = notifFileView.text()
            root.list = JSON.parse(fileContents).map((notif) => {
                return notifComponent.createObject(root, {
                    "notificationId": notif.notificationId,
                    "actions": [], // Notification actions are meaningless if they're not tracked by the server or the sender is dead
                    "appIcon": notif.appIcon,
                    "appName": notif.appName,
                    "body": notif.body,
                    "image": notif.image,
                    "summary": notif.summary,
                    "time": notif.time,
                    "urgency": notif.urgency,
                });
            });
            // Find largest notificationId
            let maxId = 0
            root.list.forEach((notif) => {
                maxId = Math.max(maxId, notif.notificationId)
            })

            console.log("[Notifications] File loaded")
            root.idOffset = maxId
            root.initDone()
        }
        onLoadFailed: (error) => {
            if(error == FileViewError.FileNotFound) {
                console.log("[Notifications] File not found, creating new file.")
                root.list = []
                notifFileView.setText(stringifyList(root.list));
            } else {
                console.log("[Notifications] Error loading file: " + error)
            }
        }
    }

    // For the vendored iRiS controls card
    readonly property bool manualDndActive: silent
}
