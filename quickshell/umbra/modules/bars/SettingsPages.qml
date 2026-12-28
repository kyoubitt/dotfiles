import QtQuick
import Quickshell
import qs.modules.common

// What is in Settings. A page has groups, a group has rows, and a row is one saved value (or a small tool) drawn by
// SettingsItem: t says how. Groups marked `more` stay folded until asked for, `tail` ones come after them.
QtObject {
    id: pages
    // fonts to offer: the ones that are installed, of the few that fit
    readonly property var fonts: [{ v: "", l: "Google Sans" }].concat(["Gabarito", "Rubik", "Cantarell", "Adwaita Sans", "Maple Mono NF CN", "JetBrainsMono Nerd Font"].filter(f => Qt.fontFamilies().includes(f)).map(f => ({ v: f, l: f.replace(/ (Nerd Font|NF CN|Sans)$/, "") }))).slice(0, 5)
    // names pages had before, still used by shortcuts and `umbra ipc settings page`
    readonly property var names: ({ overview: "Home", profile: "You", fingerprint: "Lock and power", colours: "Look", time: "You", bar: "Bar and dock", dock: "Bar and dock", launcher: "Panels", widgets: "Panels",
        controls: "You", shortcuts: "You", notifications: "Alerts", feedback: "Alerts", lock: "Lock and power", power: "Lock and power" })
    function find(name: string): int { const n = name.toLowerCase(), real = (names[n] ?? name).toLowerCase(); return list.findIndex(p => p.name.toLowerCase() === real) }
    readonly property var list: [
        { name: "Home", icon: "home", blurb: "", groups: [
            { title: "", kind: "", rows: [
                { t: "overview", label: "" } ] },
            { title: "Look", kind: "", rows: [
                { t: "looktiles", icon: "blur_on", label: "Glass", path: "bars.glass.style", def: "frosted", opts: BarStyle.looks.map(k => ({ v: k.v, l: k.l })) },
                { t: "wallpaper", icon: "wallpaper", label: "Wallpaper", acts: [ { text: "Choose…", cmd: ["qs", "ipc", "--pid", String(Quickshell.processId), "call", "wallpaper", "open"] }, { text: "Random", cmd: ["qs", "ipc", "--pid", String(Quickshell.processId), "call", "wallpaper", "random"] } ] } ] },
            { title: "Changed by you", kind: "", rows: [
                { t: "changed", label: "Changed by you" } ] },
            { title: "", kind: "", rows: [
                { t: "actions", icon: "restart_alt", label: "Shell", hint: "If something looks stuck", acts: [{ text: "Restart", cmd: ["sh", "-c", "exec \"$HOME/.config/scripts/umbra\" restart"] }] } ] } ] },
        { name: "Look", icon: "palette", blurb: "Glass, colours, wallpaper and motion", groups: [
            { title: "", kind: "", rows: [
                { t: "looktiles", icon: "blur_on", label: "Glass", path: "bars.glass.style", def: "frosted", opts: BarStyle.looks.map(k => ({ v: k.v, l: k.l })) } ] },
            { title: "Colours", kind: "", rows: [
                { t: "themes", icon: "format_paint", hint: "From wallpaper takes the colours of the picture", label: "Theme", keep: true },
                { t: "swatches", icon: "colorize", label: "Accent" },
                { t: "wallpaper", icon: "wallpaper", label: "Wallpaper", acts: [ { text: "Choose…", cmd: ["qs", "ipc", "--pid", String(Quickshell.processId), "call", "wallpaper", "open"] }, { text: "Random", cmd: ["qs", "ipc", "--pid", String(Quickshell.processId), "call", "wallpaper", "random"] } ] } ] },
            { title: "Motion", kind: "", rows: [
                { t: "choice", icon: "animation", label: "Motion", path: "bars.motion", def: "liquid", opts: [{ v: "liquid", l: "Liquid" }, { v: "quick", l: "Quick" }, { v: "off", l: "Off" }] } ] },
            { title: "Shape and text", kind: "more", rows: [
                { t: "step", icon: "rounded_corner", label: "Corners", path: "bars.shape.corners", min: 0, max: 150, by: 10, def: 100, unit: "%" },
                { t: "choice", icon: "text_fields", label: "Font", path: "bars.shape.font", def: "", opts: pages.fonts },
                { t: "step", icon: "format_size", label: "Text size", path: "bars.shape.text", min: 85, max: 115, by: 5, def: 100, unit: "%" } ] },
            { title: "Fine-tune the glass", kind: "more", rows: [
                { t: "lookpreview", label: "Preview" },
                { t: "step", icon: "opacity", hint: "Raise it if text is hard to read", label: "Darkness", path: "bars.glassTint", min: 0, max: 100, by: 5, def: 65, unit: "%" },
                { t: "choice", icon: "water_drop", hint: "White is milk glass with dark text", label: "Tint", path: "bars.glass.tint", def: "theme", opts: [{ v: "theme", l: "Theme" }, { v: "clear", l: "Clear" }, { v: "black", l: "Black" }, { v: "white", l: "White" }, { v: "accent", l: "Accent" }] },
                { t: "toggle", icon: "blur_on", hint: "Frosted only", label: "Blur", path: "bars.glass.blur", def: true },
                { t: "step", icon: "flare", label: "Light on the edge", path: "bars.glass.rim", min: 0, max: 200, by: 10, def: 100, unit: "%" },
                { t: "step", icon: "lens_blur", hint: "On the lock screen and power menu", label: "Bend", path: "bars.glass.bend", min: 0, max: 200, by: 10, def: 100, unit: "%" } ] },
            { title: "Colour scheme", kind: "more", rows: [
                { t: "choice", art: "scheme", icon: "contrast", hint: "Auto uses the glass above", label: "Scheme", path: "iris.appearance.scheme", opts: ["auto", "dark", "ink", "light"], def: "auto" },
                { t: "toggle", icon: "format_color_fill", label: "Dock and widgets follow the wallpaper", path: "iris.wallust", def: true } ] } ] },
        { name: "Bar and dock", icon: "toolbar", blurb: "The top bar, the song in it, and the dock", groups: [
            { title: "Bar", kind: "", rows: [
                { t: "choice", art: "barlook", icon: "view_carousel", label: "Style", path: "bars.top.look", opts: ["tabs", "strip"], names: { tabs: "Pills" }, def: "tabs" },
                { t: "actions", icon: "dashboard_customize", label: "What is on it", hint: "Drag blocks where you want them", acts: [{ text: "Edit bar", cmd: ["qs", "ipc", "--pid", String(Quickshell.processId), "call", "baredit", "open"] }, { text: "Reset", cmd: ["qs", "ipc", "--pid", String(Quickshell.processId), "call", "baredit", "reset"] }] },
                { t: "toggle", icon: "visibility_off", label: "Hide until the pointer is at the top", path: "bars.top.autoHide", def: false },
                { t: "toggle", icon: "partly_cloudy_day", label: "Temperature", path: "bars.top.showWeather", def: true },
                { t: "toggle", icon: "calendar_today", label: "Date", path: "bars.top.clockShowDate", def: true } ] },
            { title: "Song", kind: "", rows: [
                { t: "toggle", icon: "album", label: "Cover", path: "bars.song.cover", def: true },
                { t: "toggle", icon: "graphic_eq", label: "Moving bars", path: "bars.song.bars", def: true },
                { t: "toggle", icon: "title", label: "Title", path: "bars.song.title", def: true } ] },
            { title: "Dock", kind: "", rows: [
                { t: "choice", art: "dockstyle", icon: "dock_to_bottom", label: "Style", path: "iris.dock.style", opts: ["tiles", "classic"], def: "tiles" },
                { t: "toggle", icon: "visibility_off", label: "Hide until the pointer is at the bottom", path: "iris.dock.autoHide", def: true },
                { t: "step", icon: "fit_screen", label: "Icon size", path: "iris.dock.iconSize", min: 28, max: 64, by: 2, def: 40 },
                { t: "toggle", icon: "equalizer", label: "Music spectrum", path: "iris.dock.cava.enable", def: true } ] },
            { title: "Bar, more", kind: "more", rows: [
                { t: "step", icon: "height", label: "Height", path: "bars.top.height", min: 28, max: 44, by: 2, def: 36, unit: " px" },
                { t: "step", icon: "apps", label: "App icons before \"more\"", path: "bars.top.trayMax", min: 2, max: 12, by: 1, def: 6 },
                { t: "toggle", icon: "fullscreen", label: "Make room next to a fullscreen window", path: "bars.top.smartHide", def: true } ] },
            { title: "Dock, more", kind: "more", rows: [
                { t: "toggle", icon: "vertical_align_bottom", label: "Grow out of the edge", path: "iris.dock.notch", def: false },
                { t: "toggle", icon: "zoom_in", label: "Magnify under the pointer", path: "iris.dock.magnification", def: true },
                { t: "toggle", icon: "notifications_active", label: "Badges", path: "iris.dock.badges", def: true },
                { t: "toggle", icon: "drag_indicator", label: "Drag icons to reorder", path: "iris.dock.reorder", def: true },
                { t: "choice", art: "spectrum", icon: "graphic_eq", label: "Spectrum style", path: "iris.dock.cava.style", opts: ["wave", "inside"], def: "wave" } ] } ] },
        { name: "Panels", icon: "side_navigation", blurb: "Weather, side panels, screenshots and desktop widgets", groups: [
            { title: "Weather panel", kind: "", rows: [
                { t: "toggle", icon: "calendar_month", label: "Calendar beside it", path: "bars.today.calendar", def: false },
                { t: "reset", icon: "dashboard", hint: "Hold a part and drag it, or Tab and Shift+arrows", label: "Order", paths: { "bars.today.order": ["calendar", "ring", "weather"], "bars.today.facts": ["feels", "wind", "humidity", "rain"] }, text: "Put it back" } ] },
            { title: "Side panels", kind: "", rows: [
                { t: "toggle", icon: "side_navigation", hint: "Rest the pointer on the edge", label: "Open from the screen edge", path: "bars.sidebars.edgeHover", def: true },
                { t: "choice", art: "edges", icon: "swap_horiz", label: "Edges", path: "bars.sidebars.edgeSide", opts: ["left", "right", "both"], def: "both" },
                { t: "toggle", icon: "swipe", hint: "From the bottom for the apps", label: "Swipe in with a finger", path: "bars.sidebars.touchEdges", def: true } ] },
            { title: "Screenshots", kind: "", rows: [
                { t: "choice", icon: "screenshot_region", label: "Space and Enter", path: "bars.shots.action", def: "copy", opts: [{ v: "copy", l: "Copy" }, { v: "save", l: "Save and copy" }] } ] },
            { title: "Desktop widgets", kind: "", rows: [
                { t: "cards", icon: "widgets", label: "Desktop widgets" },
                { t: "actions", icon: "open_with", label: "Arrange", acts: [ { text: "Arrange on screen", cmd: ["qs", "ipc", "--pid", String(Quickshell.processId), "call", "widgetboard", "toggle"] }, { text: "Show all", cmd: ["qs", "ipc", "--pid", String(Quickshell.processId), "call", "widgets", "toggleAll"] } ] } ] },
            { title: "More", kind: "more", rows: [
                { t: "text", icon: "folder", label: "Screenshot folder", path: "bars.shots.folder", def: "", ghost: "Pictures/Screenshots" },
                { t: "list", icon: "hide_source", hint: "Part of a name. Typing the name still finds it", label: "Hidden from the app list", path: "iris.launcher.hidden" },
                { t: "toggle", icon: "do_not_disturb_on", label: "Focus timer turns Do not disturb on", path: "bars.sidebars.focusDnd", def: true },
                { t: "toggle", icon: "help", label: "Ask before closing important apps", path: "closeConfirm.enabled", def: false },
                { t: "toggle", icon: "magnet", label: "Widgets snap to a grid", path: "bars.board.snap", def: true },
                { t: "toggle", icon: "grid_on", label: "Draw the grid", path: "bars.board.showGrid", def: true },
                { t: "choice", icon: "grid_4x4", hint: "In pixels, 0 is off", label: "Grid size", path: "bars.board.grid", opts: [0, 8, 16, 32, 64], def: 32 } ] } ] },
        { name: "Alerts", icon: "notifications", blurb: "Messages, the volume pop-up and sounds", groups: [
            { title: "Messages", kind: "", rows: [
                { t: "choice", icon: "notifications", label: "Messages appear", path: "bars.notifications.engine", opts: [{ v: "bar", l: "From the bar" }, { v: "corner", l: "Corner" }], def: "bar" } ].concat(Config.options?.bars?.notifications?.engine !== "corner" ? [] : [{ t: "choice", art: "banner", icon: "vertical_align_top", label: "Position", path: "bars.notifications.position", opts: ["top", "bottom"], def: "top" }, { t: "step", icon: "straighten", label: "Width", path: "bars.notifications.width", min: 300, max: 520, by: 20, def: 380 }]) },
            { title: "Volume and brightness", kind: "", rows: [
                { t: "toggle", icon: "volume_up", label: "Show a pop-up", path: "bars.osd.enable", def: true },
                { t: "choice", art: "pill", icon: "vertical_align_bottom", label: "Where", path: "bars.osd.position", opts: ["bottom", "top"], def: "bottom" } ] },
            { title: "Sounds", kind: "", rows: [
                { t: "toggle", icon: "music_note", label: "Clicks and chimes", path: "bars.sounds.enable", def: true },
                { t: "slider", icon: "volume_up", label: "How loud", path: "bars.sounds.volume", def: 0.5 } ] },
            { title: "More", kind: "more", rows: [
                { t: "step", icon: "timer", label: "Pop-up stays for", path: "bars.osd.timeout", min: 800, max: 4000, by: 100, def: 1500, unit: " ms" } ] } ] },
        { name: "Lock and power", icon: "lock", blurb: "Lock screen, fingerprint, login and power menu", groups: [
            { title: "Fingerprint", kind: "", rows: [
                { t: "fingerprint", label: "Fingerprint reader" } ] },
            { title: "Lock screen", kind: "", rows: [
                { t: "locktiles", icon: "animation", label: "How the desktop goes away", hint: "One of the ticked ones, by chance. None ticked: it just locks", path: "bars.lock.effects", def: ["wave", "shatter", "curl", "burn", "drop", "flip", "glitch"],
                    opts: [{ v: "wave", l: "Wave" }, { v: "shatter", l: "Glass" }, { v: "curl", l: "Page" }, { v: "burn", l: "Fire" }, { v: "drop", l: "Water" }, { v: "flip", l: "Tiles" }, { v: "glitch", l: "Glitch" }] },
                { t: "readertiles", icon: "fingerprint", label: "Fingerprint reader", path: "bars.lock.reader", def: "liquid", opts: [{ v: "liquid", l: "Liquid" }, { v: "orbit", l: "Orbit" }, { v: "scan", l: "Scanner" }] },
                { t: "actions", icon: "visibility", label: "See it", hint: "The real thing, without needing your password: Enter closes it", acts: [{ text: "Show the lock screen", cmd: ["qs", "ipc", "--pid", String(Quickshell.processId), "call", "lockScreen", "pseudoLock"] }] },
                { t: "choice", icon: "schedule", label: "Clock", path: "bars.lock.clock", def: "glass", opts: [{ v: "glass", l: "Glass" }, { v: "plain", l: "Plain" }] },
                { t: "toggle", icon: "notifications", hint: "Who and how many, never what they say", label: "Show messages", path: "lock.showNotifications", def: true },
                { t: "toggle", icon: "music_note", label: "Show the song", path: "bars.lock.music", def: true },
                { t: "toggle", icon: "login", label: "Login screen follows the wallpaper", path: "login.followWallpaper", def: true } ] },
            { title: "Power menu", kind: "", rows: [
                { t: "flags", icon: "power_settings_new", label: "Buttons", path: "bars.power.hidden", def: [], opts: [{ v: "logout", l: "Log out" }, { v: "lock", l: "Lock" }, { v: "sleep", l: "Sleep" }, { v: "restart", l: "Restart" }, { v: "off", l: "Shut down" }] },
                { t: "step", icon: "timer", label: "Hold a button for", path: "bars.power.hold", min: 300, max: 1500, by: 50, def: 650, unit: " ms" } ] } ] },
        { name: "You", icon: "person", blurb: "Your name, clock, weather and keyboard shortcuts", groups: [
            { title: "", kind: "", rows: [
                { t: "user", label: "You" } ] },
            { title: "Clock and weather", kind: "", rows: [
                { t: "choice", icon: "schedule", label: "Clock", path: "time.format", def: "hh:mm", opts: [{ v: "hh:mm", l: "24-hour" }, { v: "hh:mm:ss", l: "24-hour, seconds" }, { v: "h:mm AP", l: "12-hour" }, { v: "h:mm:ss AP", l: "12-hour, seconds" }] },
                { t: "text", icon: "location_on", hint: "A city, then Enter. Empty guesses from your connection", label: "Weather for", path: "bar.weather.city", def: "" },
                { t: "choice", icon: "thermostat", label: "Temperature", path: "bar.weather.useUSCS", def: false, opts: [{ v: false, l: "Celsius (°C)" }, { v: true, l: "Fahrenheit (°F)" }] } ] },
            { title: "Dates and time zones", kind: "more", rows: [
                { t: "preview", icon: "schedule", label: "Right now" },
                { t: "choice", icon: "calendar_month", label: "Short date", path: "time.shortDateFormat", def: "dd/MM", opts: ["dd/MM", "MM/dd", "dd/MM/yyyy", "MM/dd/yyyy", "yyyy/MM/dd", "yyyy-MM-dd", "d MMM", "MMM d", "ddd d"].map(f => ({ v: f, l: Qt.formatDateTime(new Date(), f) })) },
                { t: "choice", icon: "event", label: "Long date", path: "time.dateFormat", def: "ddd, dd/MM", opts: ["ddd, dd/MM", "ddd, MM/dd", "ddd, dd/MM/yyyy", "ddd, MM/dd/yyyy", "dddd, d MMMM", "dddd, MMMM d", "dddd, MMMM d, yyyy", "ddd d MMM yyyy", "yyyy-MM-dd"].map(f => ({ v: f, l: Qt.formatDateTime(new Date(), f) })) },
                { t: "list", icon: "public", hint: "Like Europe/London, then Enter", label: "World clocks", path: "desktopWidgets.worldClock.timezones", keepCase: true },
                { t: "info", icon: "language", label: "System time zone", key: "tzInfo" } ] },
            { title: "Saved set-ups", kind: "more", rows: [
                { t: "profiles", icon: "badge", hint: "Your wallpaper, look, bar and dock under one name", label: "Profiles" } ] },
            { title: "Keyboard shortcuts", kind: "tail", rows: [
                { t: "binds", icon: "keyboard", label: "Keyboard shortcuts" } ] } ] }
    ]
}
