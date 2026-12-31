import QtQuick
import Quickshell
import qs.modules.common
import qs.services
import qs.modules.bars
import "../settings/SettingsSearch.js" as Search

// What the launcher can do besides opening apps: things the shell does, and every row in Settings.
QtObject {
    id: root
    function ipc(...words): void { Quickshell.execDetached(["qs", "ipc", "--pid", String(Quickshell.processId), "call", ...words]) }
    function onOff(on: bool): string { return on ? "On, Enter turns it off" : "Off, Enter turns it on" }

    // n name, w words it is also found by, i icon, d what it says under the name, f what it does
    readonly property var list: [
        { n: "Lock the screen", w: "lock", i: "lock", f: () => ipc("lockScreen", "lock") },
        { n: "Power menu", w: "log out logout restart reboot shut down shutdown sleep suspend power off", i: "power_settings_new", d: "Log out, sleep, restart, shut down", f: () => ipc("sessionScreen", "open") },
        { n: "Caffeine", w: "keep awake stay on sleep", i: "coffee", d: onOff(BarTools.caffeine), f: () => BarTools.toggleCaffeine() },
        { n: "Do not disturb", w: "mute messages notifications silent quiet dnd", i: "notifications_off", d: onOff(Notifications.silent), f: () => Notifications.toggleSilent() },
        { n: "Night light", w: "warm blue eyes", i: "bedtime", d: onOff(BarTools.nightLight), f: () => BarTools.toggleNightLight() },
        { n: "Game mode", w: "gaming performance", i: "sports_esports", f: () => ipc("gamemode", "toggle") },
        { n: "System monitor", w: "cpu processor memory ram temperature graphics task manager processes", i: "monitoring", f: () => ipc("barpopup", "open", "sysmon") },
        { n: "Take a screenshot", w: "capture picture screen shot area window", i: "screenshot_region", f: () => ipc("screenshot", "region") },
        { n: BarTools.recordPhase !== "idle" ? "Stop recording" : "Record a video", w: "screen capture recording stop area window", i: "videocam", d: BarTools.recording ? BarTools.clock(BarTools.recordSeconds) : "An area, a window or the whole screen", f: () => { if (BarTools.recordPhase !== "idle") BarTools.stopRecording(); else soon.restart() } },
        { n: "Draw on the last screenshot", w: "edit annotate", i: "edit", f: () => ipc("screenshot", "last") },
        { n: "Clipboard history", w: "copy paste copied", i: "content_paste", f: () => ipc("barpopup", "open", "clipboard") },
        { n: "Messages", w: "notifications alerts", i: "notifications", f: () => ipc("barpopup", "open", "notifications") },
        { n: "Weather", w: "forecast rain today", i: "partly_cloudy_day", f: () => ipc("barpopup", "open", "today") },
        { n: "Music and equaliser", w: "eq equalizer sound bass song player", i: "equalizer", f: () => ipc("barpopup", "open", "media") },
        { n: "Wi-Fi", w: "wifi network internet", i: "wifi", f: () => ipc("barpopup", "open", "wifi") },
        { n: "Bluetooth", w: "headphones pair device", i: "bluetooth", f: () => ipc("barpopup", "open", "bluetooth") },
        { n: "Sound", w: "volume speakers output microphone", i: "volume_up", f: () => ipc("barpopup", "open", "volume") },
        { n: "Battery", w: "power charge saver", i: "battery_full", f: () => ipc("barpopup", "open", "battery") },
        { n: "Change the wallpaper", w: "background picture", i: "wallpaper", f: () => ipc("wallpaper", "open") },
        { n: "Random wallpaper", w: "background picture surprise", i: "shuffle", f: () => ipc("wallpaper", "random") },
        { n: "Next glass look", w: "clear frosted dark theme", i: "blur_on", d: "Now " + (BarStyle.looks.find(k => k.v === BarStyle.glassStyle)?.l ?? ""), f: () => BarStyle.nextLook() },
        { n: "Quick panel", w: "toggles sidebar left controls", i: "side_navigation", f: () => ipc("sidebars", "toggle", "left") },
        { n: "Tools", w: "translate translator timer notes todo sidebar right", i: "handyman", f: () => ipc("sidebars", "toggle", "right") },
        { n: "Edit the bar", w: "blocks move top", i: "dashboard_customize", f: () => ipc("baredit", "open") },
        { n: "Arrange desktop widgets", w: "cards board", i: "widgets", f: () => ipc("widgetboard", "open") },
        { n: "Settings", w: "options preferences", i: "settings", f: () => ipc("settings", "open") },
        { n: "Restart the shell", w: "umbra reload bar stuck", i: "restart_alt", f: () => Quickshell.execDetached(["sh", "-c", "exec \"$HOME/.config/scripts/umbra\" restart"]) }
    ].concat(Config.options?.music?.on ?? true ? [{ n: "Orbit", w: "music player songs library", i: "music_note", f: () => ipc("music", "open") }] : [])
     .concat(!Focus.offered ? [] : Focus.on ? [{ n: "Stop focusing", w: "focus mode work quiet end", i: "self_improvement", d: BarTools.clock(Focus.left) + " left", f: () => Focus.stop() }]
        : [Focus.usual, 25, 50].filter((m, i, all) => all.indexOf(m) === i).map(m => ({ n: "Focus for " + m + " minutes", w: "focus mode work quiet concentrate timer pomodoro", i: "self_improvement", d: "Messages wait until you are done", f: () => Focus.start(m) })))
    // the launcher has to be out of the picture first
    readonly property Timer later: Timer { id: soon; interval: 350; onTriggered: root.ipc("screenshot", "video") }

    // every word has to start a word of the name or of the other words
    function find(q: string): var {
        const words = q.toLowerCase().split(/\s+/).filter(w => w !== ""), out = []
        list.forEach((a, i) => {
            const name = a.n.toLowerCase(), all = (name + " " + a.w).split(/[\s-]+/).concat(name)
            if (words.length > 0 && words.every(w => all.some(x => x.startsWith(w))))
                out.push({ i: i, score: name.startsWith(q) ? 40000 : words.every(w => name.split(/\s+/).some(x => x.startsWith(w))) ? 20000 : 9000 })
        })
        return out
    }

    // ---- Settings: made on the first search, not with the shell
    readonly property Component bookC: Component { SettingsPages {} }
    property var index: null
    function settings(q: string): var {
        if (!index) { const book = bookC.createObject(root); index = Search.buildIndex(book.list, []).map(e => Object.assign(e, { icon: book.list[e.page].icon })); book.destroy() }
        return Search.search(index, q).slice(0, 4)
    }
}
