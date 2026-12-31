pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common

// What niri says about windows, workspaces, screens and the keyboard, and a way to ask it for something. One connection
// only listens, the other takes the requests. https://yalter.github.io/niri/niri_ipc/
Singleton {
    id: root

    property var windows: []                // left to right: by screen, workspace, column, place in the column
    property var workspaces: ({})           // by id
    property var allWorkspaces: []          // by their number
    property var outputs: ({})              // by name
    property var activeIn: ({})             // workspace id -> its active window, kept apart so a change of focus does not rebuild the workspaces
    property var mruWindowIds: []           // the window used last comes first
    property var activeWindow: null
    property bool inOverview: false
    property var keyboardLayoutNames: []
    property int currentKeyboardLayoutIndex: 0
    readonly property var focusedWorkspace: allWorkspaces.find(w => w.is_focused) ?? null
    property string currentOutput: ""       // stays when nothing has the focus
    onFocusedWorkspaceChanged: if (focusedWorkspace) currentOutput = focusedWorkspace.output ?? ""
    signal configLoadFinished(ok: bool, error: string)

    // ---- the two connections
    NiriLine {
        id: news
        onOpened: say("EventStream")
        parser: SplitParser {
            onRead: line => {
                let event = null
                try { event = JSON.parse(line) } catch (e) { return console.warn("[Niri] not understood:", line) }
                for (const name in event) if (name in root.on) root.on[name](event[name])
            }
        }
    }
    NiriLine {
        id: requests
        onOpened: look.start()
        parser: SplitParser { onRead: line => { try { const all = JSON.parse(line).Ok?.Outputs; if (all) { root.outputs = all; root.publish() } } catch (e) {} } }
    }
    // a new setting or screen needs a moment before niri tells its true size
    Timer { id: look; interval: 200; onTriggered: root.send("Outputs") }
    function send(what: var): bool {
        if (requests.connected) requests.say(what)
        return requests.connected
    }

    // ---- what is told. Every window and workspace that changes is a new object and the rest stay the same ones, so only
    // what really changed is drawn again.
    property var held: new Map()            // the windows by id, ahead of `windows` while a burst of news comes in
    property bool sorted: true              // whether one has moved since they were put in order
    Timer { id: burst; interval: Config.options?.gameMode?.niriWindowListUpdateIntervalMs ?? 50; onTriggered: root.publish() }
    function later(): void { sorted = false; if (!burst.running) burst.start() }

    function place(w: var): var {
        const space = workspaces[w.workspace_id], screen = outputs[space?.output]?.logical, spot = w.layout?.pos_in_scrolling_layout
        return [screen?.x, screen?.y, space?.idx, spot?.[0], spot?.[1], w.id].map(n => n ?? 1e6)
    }
    function publish(): void {
        burst.stop()
        const spots = new Map([...held.values()].map(w => [w, place(w)]))
        windows = [...spots.keys()].sort((a, b) => { const i = spots.get(a), k = spots.get(b), n = i.findIndex((v, j) => v !== k[j]); return n < 0 ? 0 : i[n] - k[n] })
        sorted = true
        activeWindow = windows.find(w => w.is_focused) ?? null
    }
    function used(id: int): void { if (mruWindowIds[0] !== id) mruWindowIds = [id, ...mruWindowIds.filter(i => i !== id)] }
    function light(id: var): void {
        for (const [key, w] of held) if (w.is_focused !== (key === id)) held.set(key, Object.assign({}, w, { is_focused: key === id }))
    }
    // by id
    function byId(list: var, of: var): var { const o = {}; for (const w of list) o[w.id] = of(w); return o }
    function setSpaces(all: var): void { workspaces = all; allWorkspaces = Object.values(all).sort((a, b) => a.idx - b.idx) }

    readonly property var on: ({
        WindowsChanged: d => {
            held = new Map(d.windows.map(w => [w.id, w]))
            // the shell has just started: niri knows when each was last used
            const at = w => w.is_focused ? Infinity : (w.focus_timestamp?.secs ?? 0) + (w.focus_timestamp?.nanos ?? 0) / 1e9
            if (mruWindowIds.length === 0) mruWindowIds = d.windows.slice().sort((a, b) => at(b) === at(a) ? 0 : at(b) - at(a)).map(w => w.id)
            later()
        },
        WindowOpenedOrChanged: d => {
            // a new window that has the focus is only told about here
            if (d.window.is_focused) { light(d.window.id); used(d.window.id) }
            held.set(d.window.id, d.window)
            later()
        },
        WindowClosed: d => { held.delete(d.id); mruWindowIds = mruWindowIds.filter(i => i !== d.id); later() },
        WindowLayoutsChanged: d => {
            for (const [id, layout] of d.changes) if (held.has(id)) held.set(id, Object.assign({}, held.get(id), { layout }))
            later()
        },
        WindowFocusChanged: d => {
            if (d.id !== null) used(d.id)
            light(d.id)
            // at once, and nothing has moved: the order stands
            if (sorted) { windows = windows.map(w => held.get(w.id) ?? w); activeWindow = held.get(d.id) ?? null } else publish()
        },
        WorkspacesChanged: d => {
            activeIn = byId(d.workspaces, w => w.active_window_id ?? -1)
            setSpaces(byId(d.workspaces, w => w))
            if (d.workspaces.some(w => w.output && !(w.output in outputs))) look.start()
            later()
        },
        WorkspaceActivated: d => {
            const screen = workspaces[d.id]?.output
            setSpaces(byId(Object.values(workspaces), w => {
                const it = w.id === d.id, active = w.output === screen ? it : w.is_active, focused = d.focused ? it : w.is_focused
                return active === w.is_active && focused === w.is_focused ? w : Object.assign({}, w, { is_active: active, is_focused: focused })
            }))
        },
        WorkspaceActiveWindowChanged: d => { activeIn = Object.assign({}, activeIn, { [d.workspace_id]: d.active_window_id ?? -1 }) },
        WorkspaceUrgencyChanged: d => { const w = workspaces[d.id]; if (w) setSpaces(Object.assign({}, workspaces, { [d.id]: Object.assign({}, w, { is_urgent: d.urgent }) })) },
        OverviewOpenedOrClosed: d => { inOverview = d.is_open },
        KeyboardLayoutsChanged: d => { keyboardLayoutNames = d.keyboard_layouts.names; currentKeyboardLayoutIndex = d.keyboard_layouts.current_idx },
        KeyboardLayoutSwitched: d => { currentKeyboardLayoutIndex = d.idx },
        ConfigLoaded: d => { if (!d.failed) look.start(); configLoadFinished(!d.failed, d.error ?? "") }
    })

    // ---- what is asked for
    function act(name: string, args = {}): bool { return send({ Action: { [name]: args } }) }
    function focusWindow(id: int): bool { return act("FocusWindow", { id }) }
    function closeWindow(id: int): bool { return act("CloseWindow", { id }) }
    function switchToWorkspace(number: int): bool { return act("FocusWorkspace", { reference: { Index: number } }) }
}
