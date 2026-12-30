pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.modules.common
import qs.modules.desktopWidgets

// Putting desktop widgets somewhere: add, remove, place, size, tidy up, and undo for all of it. The editor on the desktop
// and the Widgets tab of the right panel both work through this, so they always agree.
Singleton {
    id: root

    function cfg(name: string): var { return Config.options?.desktopWidgets?.[name] ?? null }
    // Where a card sits (top-left corner) on a screen of this size, from its anchor and margins.
    function posOf(name: string, W: real, H: real): point {
        const c = root.cfg(name), card = WidgetRegistry.sizeOf(name)
        const a = c?.anchor ?? "topLeft"
        const x = a.endsWith("Right") ? W - card.w - (c?.mx ?? 0) : a.endsWith("Left") ? (c?.mx ?? 0) : (W - card.w) / 2 + (c?.mx ?? 0)
        const y = a.startsWith("bottom") ? H - card.h - (c?.my ?? 0) : a.startsWith("top") ? (c?.my ?? 0) : (H - card.h) / 2 + (c?.my ?? 0)
        return Qt.point(Math.round(x), Math.round(y))
    }
    // ---- Undo / redo / reset: a snapshot of every card's switch and place is kept before each change.
    property var undoStack: []
    property var redoStack: []
    function snapshot(): var {
        const s = {}
        for (const card of WidgetRegistry.cards) {
            const c = root.cfg(card.name)
            if (c) s[card.name] = { enable: c.enable, anchor: c.anchor, mx: c.mx, my: c.my }
        }
        s["__scales"] = [].concat(Config.options?.desktopWidgets?.scales ?? [])
        return s
    }
    function pushUndo(): void { root.undoStack = root.undoStack.concat([root.snapshot()]).slice(-60); root.redoStack = [] }
    function restore(s: var): void {
        if (s["__scales"] && Config.options?.desktopWidgets) Config.options.desktopWidgets.scales = s["__scales"]
        for (const n in s) {
            if (n === "__scales") continue
            const c = root.cfg(n)
            if (!c) continue
            c.anchor = s[n].anchor; c.mx = s[n].mx; c.my = s[n].my
            DesktopWidgets.set(n, s[n].enable)
        }
    }
    function undo(): void {
        if (root.undoStack.length === 0) return
        const last = root.undoStack[root.undoStack.length - 1]
        root.redoStack = root.redoStack.concat([root.snapshot()])
        root.undoStack = root.undoStack.slice(0, -1)
        root.restore(last)
    }
    function redo(): void {
        if (root.redoStack.length === 0) return
        const next = root.redoStack[root.redoStack.length - 1]
        root.undoStack = root.undoStack.concat([root.snapshot()])
        root.redoStack = root.redoStack.slice(0, -1)
        root.restore(next)
    }
    // Every card back to where it sits out of the box (the switches stay as they are). Undo brings the old places back.
    function resetAll(): void {
        root.pushUndo()
        for (const card of WidgetRegistry.cards) {
            const d = WidgetRegistry.defaults[card.name], c = root.cfg(card.name)
            if (d && c) { c.anchor = d.anchor; c.mx = d.mx; c.my = d.my }
        }
        if (Config.options?.desktopWidgets) Config.options.desktopWidgets.scales = []
    }
    function setCardScale(name: string, v: real): void { root.pushUndo(); WidgetRegistry.setScale(name, v) }
    function removeCard(name: string): void { root.pushUndo(); DesktopWidgets.set(name, false) }
    Timer { id: nudgeTimer; interval: 700 }

    function place(name: string, x: real, y: real, W: real, H: real): void { root.pushUndo(); root.placeRaw(name, x, y, W, H) }
    // Writes a top-left position back as the nearest anchor plus margins.
    function placeRaw(name: string, x: real, y: real, W: real, H: real): void {
        const c = root.cfg(name), card = WidgetRegistry.sizeOf(name)
        if (!c) return
        x = Math.round(Math.max(0, Math.min(W - card.w, x)))
        y = Math.round(Math.max(0, Math.min(H - card.h, y)))
        const cx = x + card.w / 2, cy = y + card.h / 2
        const h = cx < W / 3 ? "Left" : cx > 2 * W / 3 ? "Right" : "Center"
        const v = cy < H / 3 ? "top" : cy > 2 * H / 3 ? "bottom" : "center"
        c.anchor = v + h
        c.mx = h === "Left" ? x : h === "Right" ? Math.round(W - x - card.w) : Math.round(x - (W - card.w) / 2)
        c.my = v === "top" ? y : v === "bottom" ? Math.round(H - y - card.h) : Math.round(y - (H - card.h) / 2)
    }
    function add(name: string): void {
        const c = root.cfg(name)
        if (!c) return
        const s = Quickshell.screens[0], card = WidgetRegistry.sizeOf(name)
        const at = WidgetRegistry.snap((s.width - card.w) / 2, (s.height - card.h) / 2, card.w, card.h, s.width, s.height, root.rects(name, s.width, s.height), 0, false, false)
        root.pushUndo()
        DesktopWidgets.set(name, true)
        const f = root.freeSpot(at.x, at.y, card.w, card.h, root.rects(name, s.width, s.height), s.width, s.height)
        root.placeRaw(name, f.x, f.y, s.width, s.height)
    }
    function nudge(name: string, dx: int, dy: int): void {
        const s = Quickshell.screens[0], p = root.posOf(name, s.width, s.height)
        if (!nudgeTimer.running) root.pushUndo()      // one undo step for a run of key presses
        nudgeTimer.restart()
        root.placeRaw(name, p.x + dx, p.y + dy, s.width, s.height)
    }
    // Rectangles of the other enabled cards, for snapping and overlap checks.
    function rects(except: string, W: real, H: real): var {
        const out = []
        for (const card of WidgetRegistry.cards) {
            if (card.name === except || !DesktopWidgets.enabled(card.name)) continue
            const p = root.posOf(card.name, W, H)
            const sz = WidgetRegistry.sizeOf(card.name)
            out.push({ x: p.x, y: p.y, w: sz.w, h: sz.h })
        }
        return out
    }
    // Nearest spot to (x, y) where the card overlaps no other: beside, above or below a neighbour.
    function freeSpot(x: real, y: real, w: real, h: real, others: var, W: real, H: real): point {
        const hit = (cx, cy) => others.some(o => cx < o.x + o.w && cx + w > o.x && cy < o.y + o.h && cy + h > o.y)
        if (!hit(x, y)) return Qt.point(x, y)
        let best = null, bestD = 1e18
        const gap = 8
        for (const o of others) {
            for (const c of [[o.x + o.w + gap, y], [o.x - w - gap, y], [x, o.y + o.h + gap], [x, o.y - h - gap]]) {
                const cx = Math.max(0, Math.min(W - w, c[0])), cy = Math.max(0, Math.min(H - h, c[1]))
                if (hit(cx, cy)) continue
                const d = (cx - x) * (cx - x) + (cy - y) * (cy - y)
                if (d < bestD) { bestD = d; best = Qt.point(cx, cy) }
            }
        }
        return best ?? Qt.point(x, y)
    }
    // Packs the enabled cards left to right, top to bottom.
    function tidy(): void {
        const s = Quickshell.screens[0]
        const g = 8
        root.pushUndo()
        let x = Math.ceil(60 / g) * g, y = Math.ceil(110 / g) * g, rowH = 0
        for (const card of WidgetRegistry.cards) {
            if (!DesktopWidgets.enabled(card.name)) continue
            const sz = WidgetRegistry.sizeOf(card.name)
            if (x + sz.w > s.width - 60) { x = Math.ceil(60 / g) * g; y += Math.ceil((rowH + 16) / g) * g; rowH = 0 }
            root.placeRaw(card.name, x, y, s.width, s.height)
            x += Math.ceil((sz.w + 16) / g) * g; rowH = Math.max(rowH, sz.h)
        }
    }

    // To a corner, an edge or the middle: "topLeft", "centerCenter", ... beside a card that is there already.
    function dock(name: string, anchor: string): void {
        const c = root.cfg(name)
        if (!c) return
        const s = Quickshell.screens[0], card = WidgetRegistry.sizeOf(name), side = 60, top = BarStyle.barHeight + 40
        const x = anchor.endsWith("Left") ? side : anchor.endsWith("Right") ? s.width - card.w - side : (s.width - card.w) / 2
        const y = anchor.startsWith("top") ? top : anchor.startsWith("bottom") ? s.height - card.h - side : (s.height - card.h) / 2
        const f = root.freeSpot(x, y, card.w, card.h, root.rects(name, s.width, s.height), s.width, s.height)
        root.pushUndo()
        root.placeRaw(name, f.x, f.y, s.width, s.height)
    }
    // The widgets that also stand in the right panel.
    readonly property var pinned: (Config.options?.bars?.sidebars?.pinned ?? []).filter(n => WidgetRegistry.cards.some(c => c.name === n))
    function pin(name: string, on: bool): void {
        const sb = Config.options?.bars?.sidebars
        if (!sb) return
        sb.pinned = root.pinned.filter(n => n !== name).concat(on ? [name] : [])
        sb.expanded = [...sb.expanded].filter(n => n !== "w:" + name).concat(on ? ["w:" + name] : [])
    }
}
