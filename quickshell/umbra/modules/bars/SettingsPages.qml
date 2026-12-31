import QtQuick
import Quickshell
import qs.modules.common
import qs.services

// What is in Settings. A heading (`head`) has pages, a page has groups, a group has rows, and a row is one
// saved value (or a small tool) drawn by SettingsItem: t says how.
QtObject {
    id: pages
    readonly property var mics: Audio.inputDevices.filter(n => !n.name.startsWith("umbra")).map(n => ({ v: n.name, l: n.nickname || n.description || n.name }))
    // fonts to offer: the ones that are installed, of the few that fit
    readonly property var fonts: [{ v: "", l: "Google Sans" }].concat(["Sumi Maple", "Gabarito", "Rubik", "Cantarell", "Adwaita Sans", "Maple Mono NF CN", "JetBrainsMono Nerd Font"].filter(f => Qt.fontFamilies().includes(f)).map(f => ({ v: f, l: f.replace(/ (Nerd Font|NF CN|Sans)$/, "") }))).slice(0, 6)
    // names pages had before, still used by shortcuts and `umbra ipc settings page`
    readonly property var names: ({ overview: "Home", colours: "Theme", time: "Clock and weather", widgets: "Desktop widgets", controls: "Shortcuts", notifications: "Alerts",
        feedback: "Alerts", lock: "Lock screen", power: "Power menu", messages: "Alerts", "volume pop-up": "Alerts", sounds: "Alerts", motion: "Motion and text",
        "text and corners": "Motion and text", song: "Bar", weather: "Weather and tools", clipboard: "Weather and tools", tools: "Weather and tools",
        launcher: "Launcher and browser", browser: "Launcher and browser", terminal: "Terminal and files", files: "Terminal and files", "starting up": "Power menu", "saved set-ups": "Profile" })
    // a page by its name, or the first page under a heading
    function find(name: string): int {
        const n = name.toLowerCase(), real = (names[n] ?? name).toLowerCase(), i = list.findIndex(p => p.name.toLowerCase() === real)
        return i >= 0 ? i : list.findIndex(p => p.head.toLowerCase() === real)
    }
    readonly property var heads: [{ name: "Home", icon: "home" }, { name: "Look", icon: "palette" }, { name: "Bar and dock", icon: "toolbar" }, { name: "Panels", icon: "side_navigation" }, { name: "Apps", icon: "apps" }, { name: "Alerts", icon: "notifications" }, { name: "Lock and power", icon: "lock" }, { name: "Extras", icon: "extension" }, { name: "You", icon: "person" }]
    readonly property var list: [
        // ---- Home
        { head: "Home", name: "Home", icon: "home", blurb: "", groups: [
            { title: "", rows: [
                { t: "overview", label: "" } ] },
            { title: "Changed by you", rows: [
                { t: "changed", label: "Changed by you" } ] },
            { title: "", rows: [
                { t: "actions", icon: "restart_alt", label: "Shell", hint: "If something looks stuck", acts: [{ text: "Restart", cmd: ["sh", "-c", "exec \"$HOME/.config/scripts/umbra\" restart"] }] } ] } ] },
        // ---- Look
        { head: "Look", name: "Glass", icon: "blur_on", blurb: "What panels, bar and windows are made of", groups: [
            { title: "", rows: [
                { t: "looktiles", icon: "blur_on", label: "Glass", hint: "Clear: see-through and sharp. Frosted: blurred. Dark: solid. The file manager follows", path: "bars.glass.style", def: "frosted", opts: BarStyle.looks.map(k => ({ v: k.v, l: k.l })) } ] },
            { title: "Fine-tune", rows: [
                { t: "glasspreview", label: "" },
                { t: "step", icon: "opacity", hint: "0 is as thin as text can still be read on", label: "Darkness", path: "bars.glassTint", min: 0, max: 100, by: 5, def: 65, unit: "%" },
                { t: "step", icon: "flare", hint: "From above, as if a lamp hung over it", label: "Light on the glass", path: "bars.glass.rim", min: 0, max: 200, by: 10, def: 100, unit: "%" },
                { t: "step", icon: "lens_blur", hint: "The round buttons of the power menu", label: "Bend", path: "bars.glass.bend", min: 0, max: 200, by: 10, def: 100, unit: "%" },
                { t: "choice", icon: "water_drop", hint: "White is milk glass", label: "Tint", path: "bars.glass.tint", def: "theme", opts: [{ v: "theme", l: "Theme" }, { v: "clear", l: "Clear" }, { v: "black", l: "Black" }, { v: "white", l: "White" }, { v: "accent", l: "Accent" }] },
                { t: "toggle", icon: "blur_on", hint: "Frosted only: softens the wallpaper behind it", label: "Blur", path: "bars.glass.blur", def: true } ] } ] },
        { head: "Look", name: "Theme", icon: "format_paint", blurb: "Everything takes its colours from here", groups: [
            { title: "", rows: [
                { t: "themes", icon: "format_paint", hint: "From wallpaper takes the colours of the picture", label: "Theme", keep: true },
                { t: "swatches", icon: "colorize", label: "Accent" } ] },
            { title: "Light and dark", rows: [
                { t: "choice", art: "scheme", icon: "contrast", hint: "Auto uses the glass above", label: "Scheme", path: "iris.appearance.scheme", opts: ["auto", "dark", "ink", "light"], def: "auto" } ] } ] },
        { head: "Look", name: "Wallpaper", icon: "wallpaper", blurb: "", groups: [
            { title: "", rows: [
                { t: "wallpaper", icon: "wallpaper", label: "Wallpaper", acts: [ { text: "Choose…", cmd: ["qs", "ipc", "--pid", String(Quickshell.processId), "call", "wallpaper", "open"] }, { text: "Random", cmd: ["qs", "ipc", "--pid", String(Quickshell.processId), "call", "wallpaper", "random"] } ] } ] },
            { title: "When it changes", rows: [
                { t: "transitions", icon: "animation", label: "Transition", hint: "Click one to see it above and keep it. Random never shows the same one twice in a row", path: "bars.wallpaper.transition", def: "random" },
                { t: "choice", icon: "speed", label: "Speed", path: "bars.wallpaper.speed", def: "normal", opts: [{ v: "slow", l: "Slow" }, { v: "normal", l: "Normal" }, { v: "fast", l: "Fast" }] } ] },
            { title: "Picker", rows: [
                { t: "choice", icon: "blur_on", label: "Background", hint: "Clear shows the wallpaper sharp, Frosted softens it", path: "bars.wallpaper.glass", def: "clear", opts: [{ v: "clear", l: "Clear" }, { v: "frosted", l: "Frosted" }, { v: "dark", l: "Dark" }] },
                { t: "step", icon: "opacity", label: "Darkness", path: "bars.wallpaper.dark", min: 0, max: 90, by: 5, def: 25, unit: "%" },
                { t: "choice", icon: "photo_size_select_large", label: "Size of the pictures", path: "bars.wallpaper.size", def: "medium", opts: [{ v: "small", l: "Small" }, { v: "medium", l: "Medium" }, { v: "large", l: "Large" }] },
                { t: "choice", icon: "palette", label: "Colours match", hint: "Any colour in the picture, or only its main one", path: "bars.wallpaper.match", def: "any", opts: [{ v: "any", l: "Any" }, { v: "main", l: "Main" }] },
                { t: "toggle", icon: "123", label: "Numbers on the colours", hint: "How many pictures have it", path: "bars.wallpaper.numbers", def: true } ] },
            { title: "Video wallpapers", rows: [
                { t: "toggle", icon: "movie", label: "Play videos", hint: "Put mp4, webm or mkv files in Pictures/Wallpapers. Off shows a still picture", path: "bars.wallpaper.video", def: true },
                { t: "toggle", icon: "battery_saver", label: "Pause on battery", path: "bars.wallpaper.battery", def: true } ] } ] },
        { head: "Look", name: "Motion and text", icon: "animation", blurb: "", groups: [
            { title: "", rows: [
                { t: "choice", icon: "animation", label: "Motion", path: "bars.motion", def: "liquid", opts: [{ v: "liquid", l: "Liquid" }, { v: "quick", l: "Quick" }, { v: "off", l: "Off" }] } ] },
            { title: "Text and corners", rows: [
                { t: "choice", icon: "text_fields", label: "Font", path: "bars.shape.font", def: "", opts: pages.fonts },
                { t: "step", icon: "format_size", label: "Text size", path: "bars.shape.text", min: 85, max: 115, by: 5, def: 100, unit: "%" },
                { t: "step", icon: "rounded_corner", label: "Corners", path: "bars.shape.corners", min: 0, max: 150, by: 10, def: 100, unit: "%" } ] } ] },
        // ---- Bar and dock
        { head: "Bar and dock", name: "Bar", icon: "toolbar", blurb: "", groups: [
            { title: "", rows: [
                { t: "choice", art: "barlook", icon: "view_carousel", label: "Style", path: "bars.top.look", opts: ["tabs", "strip"], names: { tabs: "Pills" }, def: "tabs" },
                { t: "actions", icon: "dashboard_customize", label: "What is on it", hint: "Drag blocks where you want them", acts: [{ text: "Edit bar", cmd: ["qs", "ipc", "--pid", String(Quickshell.processId), "call", "baredit", "open"] }, { text: "Reset", cmd: ["qs", "ipc", "--pid", String(Quickshell.processId), "call", "baredit", "reset"] }] },
                { t: "toggle", icon: "visibility_off", label: "Hide until the pointer is at the top", path: "bars.top.autoHide", def: false },
                { t: "toggle", icon: "partly_cloudy_day", label: "Temperature", path: "bars.top.showWeather", def: true },
                { t: "toggle", icon: "calendar_today", label: "Date", path: "bars.top.clockShowDate", def: true } ] },
            { title: "Details", rows: [
                { t: "step", icon: "height", label: "Height", path: "bars.top.height", min: 28, max: 44, by: 2, def: 36, unit: " px" },
                { t: "step", icon: "apps", label: "App icons before \"more\"", path: "bars.top.trayMax", min: 2, max: 12, by: 1, def: 6 },
                { t: "toggle", icon: "fullscreen", label: "Make room next to a fullscreen window", path: "bars.top.smartHide", def: true } ] },
            { title: "Song", rows: [
                { t: "toggle", icon: "album", label: "Cover", path: "bars.song.cover", def: true },
                { t: "toggle", icon: "graphic_eq", label: "Moving bars", path: "bars.song.bars", def: true },
                { t: "toggle", icon: "title", label: "Title", path: "bars.song.title", def: true } ] } ] },
        { head: "Bar and dock", name: "Dock", icon: "dock_to_bottom", blurb: "", groups: [
            { title: "", rows: [
                { t: "choice", art: "dockstyle", icon: "dock_to_bottom", label: "Style", path: "iris.dock.style", opts: ["tiles", "classic"], def: "tiles" },
                { t: "toggle", icon: "visibility_off", label: "Hide until the pointer is at the bottom", path: "iris.dock.autoHide", def: true },
                { t: "step", icon: "fit_screen", label: "Icon size", path: "iris.dock.iconSize", min: 28, max: 64, by: 2, def: 40 },
                { t: "toggle", icon: "zoom_in", label: "Magnify under the pointer", path: "iris.dock.magnification", def: true } ] },
            { title: "Details", rows: [
                { t: "toggle", icon: "equalizer", label: "Music spectrum", path: "iris.dock.cava.enable", def: true },
                { t: "choice", art: "spectrum", icon: "graphic_eq", label: "Spectrum style", path: "iris.dock.cava.style", opts: ["wave", "inside"], def: "wave" },
                { t: "toggle", icon: "vertical_align_bottom", label: "Rest on the screen edge", hint: "For the classic style; tiles always do", path: "iris.dock.notch", def: false },
                { t: "toggle", icon: "notifications_active", label: "Badges", path: "iris.dock.badges", def: true },
                { t: "toggle", icon: "drag_indicator", label: "Drag icons to reorder", path: "iris.dock.reorder", def: true } ] } ] },
        // ---- Panels
        { head: "Panels", name: "Side panels", icon: "side_navigation", blurb: "", groups: [
            { title: "", rows: [
                { t: "toggle", icon: "side_navigation", hint: "Rest the pointer on the edge", label: "Open from the screen edge", path: "bars.sidebars.edgeHover", def: true },
                { t: "toggle", icon: "select_window", hint: "Otherwise only where the desktop shows", label: "Also over windows", path: "bars.sidebars.edgeOverWindows", def: false },
                { t: "choice", art: "edges", icon: "swap_horiz", label: "Edges", path: "bars.sidebars.edgeSide", opts: ["left", "right", "both"], def: "both" },
                { t: "toggle", icon: "swipe", hint: "From the bottom for the apps", label: "Swipe in with a finger", path: "bars.sidebars.touchEdges", def: true } ] },
            { title: "What is in them", rows: [
                { t: "flags", icon: "dock_to_right", label: "Left panel", path: "bars.sidebars.leftHidden", def: [], opts: (Config.options?.bars?.extras?.phone?.on ? [{ v: "phone", l: "Phone" }] : []).concat([{ v: "apps", l: "Apps and folders" }, { v: "sound", l: "Sound per app" }, { v: "computer", l: "Computer" }, { v: "walls", l: "Wallpapers" }, { v: "shots", l: "Screenshots" }, { v: "tasks", l: "Tasks" }]) },
                { t: "flags", icon: "dock_to_left", label: "Right panel", path: "bars.sidebars.rightHidden", def: [], opts: [{ v: "timer", l: "Timer" }, { v: "calculator", l: "Calculator" }, { v: "converter", l: "Converter" }, { v: "notes", l: "Notes" }] } ] } ] },
        { head: "Panels", name: "Weather and tools", icon: "partly_cloudy_day", blurb: "", groups: [
            { title: "Weather", rows: [
                { t: "toggle", icon: "calendar_month", label: "Calendar beside it", path: "bars.today.calendar", def: false },
                { t: "reset", icon: "dashboard", hint: "Hold a part and drag it, or Tab and Shift+arrows", label: "Order", paths: { "bars.today.order": ["calendar", "ring", "weather"], "bars.today.facts": ["feels", "wind", "humidity", "rain"] }, text: "Put it back" } ] },
            { title: "Clipboard", rows: [
                { t: "list", icon: "push_pin", hint: "A text, then Enter. These never leave the list", label: "Always there", ghost: "Add a text, then Enter", path: "bars.clipboard.pinned", keepCase: true },
                { t: "actions", icon: "content_paste", label: "History", acts: [{ text: "Open", cmd: ["qs", "ipc", "--pid", String(Quickshell.processId), "call", "barpopup", "open", "clipboard"] }] } ] },
            { title: "Tools", rows: [
                { t: "toggle", icon: "help", label: "Ask before closing important apps", path: "closeConfirm.enabled", def: false } ] } ] },
        { head: "Panels", name: "Desktop widgets", icon: "widgets", blurb: "", groups: [
            { title: "", rows: [
                { t: "cards", icon: "widgets", label: "Desktop widgets" },
                { t: "actions", icon: "open_with", label: "Arrange", acts: [ { text: "Edit", cmd: ["qs", "ipc", "--pid", String(Quickshell.processId), "call", "sidebars", "widgets"] }, { text: "Move freely", cmd: ["qs", "ipc", "--pid", String(Quickshell.processId), "call", "widgetboard", "toggle"] }, { text: "Show all", cmd: ["qs", "ipc", "--pid", String(Quickshell.processId), "call", "widgets", "toggleAll"] } ] } ] } ] },
        // ---- Apps
        { head: "Apps", name: "Launcher and browser", icon: "search", blurb: "", groups: [
            { title: "Launcher", rows: [
                { t: "list", icon: "hide_source", hint: "Part of a name. Typing the name still finds it", label: "Hidden from the app list", path: "iris.launcher.hidden" } ] },
            { title: "Browser", rows: [
                { t: "browser", label: "", hint: "" } ] } ] },
        { head: "Apps", name: "Screen capture", icon: "screenshot_region", blurb: "Screenshots and recordings", groups: [
            { title: "", rows: [
                { t: "choice", icon: "screenshot_region", label: "When I let go", hint: "The tools let you change the box and draw before it is taken", path: "bars.shots.release", def: "done", opts: [{ v: "done", l: "Copy and save" }, { v: "copy", l: "Copy" }, { v: "tools", l: "Show the tools" }] },
                { t: "toggle", icon: "arrow_selector_tool", label: "Show the pointer", path: "bars.shots.shotPointer", def: false },
                { t: "text", icon: "folder", label: "Screenshot folder", path: "bars.shots.folder", def: "", ghost: "Pictures/Screenshots" } ] },
            { title: "Recording", rows: [
                { t: "toggle", icon: "volume_up", hint: "What the speakers play", label: "Record the sound", path: "bars.shots.sound", def: true },
                { t: "slider", icon: "volume_up", label: "Loudness of the sound", hint: "In the video only, your speakers stay as they are", path: "bars.shots.soundLevel", def: 1 },
                { t: "toggle", icon: "mic", label: "Record the microphone", path: "bars.shots.mic", def: false },
                { t: "slider", icon: "mic", label: "Loudness of the microphone", path: "bars.shots.micLevel", def: 1 } ].concat(pages.mics.length > 1 ? [
                { t: "choice", icon: "settings_voice", label: "Which microphone", wrap: true, path: "bars.shots.micName", def: "", opts: [{ v: "", l: "The one in use" }].concat(pages.mics) }] : [], [
                { t: "toggle", icon: "replay", label: "Instant Replay", hint: "Keeps the last moments of the screen in memory. Alt+F10 saves them", path: "bars.shots.replay", def: false },
                { t: "choice", icon: "history", label: "How far back", path: "bars.shots.replayLength", def: 120, opts: [{ v: 30, l: "30 s" }, { v: 60, l: "1 min" }, { v: 120, l: "2 min" }, { v: 300, l: "5 min" }] },
                { t: "toggle", icon: "arrow_selector_tool", label: "Show the pointer", path: "bars.shots.pointer", def: true },
                { t: "toggle", icon: "timer_3_alt_1", label: "Count down before it starts", path: "bars.shots.countdown", def: true },
                { t: "choice", icon: "high_quality", label: "Quality", hint: "Better means a larger file", path: "bars.shots.quality", def: "good", opts: [{ v: "small", l: "Small" }, { v: "good", l: "Good" }, { v: "very", l: "Very good" }, { v: "best", l: "Best" }] },
                { t: "choice", icon: "speed", label: "Frames per second", hint: BarTools.fastest < 100 ? "Your screen shows " + BarTools.fastest : "Higher is smoother", path: "bars.shots.fps", def: 30, opts: [24, 30, 60, 120].filter(n => n <= Math.max(30, BarTools.fastest)).map(n => ({ v: n, l: String(n) })) },
                { t: "toggle", icon: "picture_in_picture", label: "Floating buttons while recording", hint: "Pause and stop are always in the bar", path: "bars.shots.pill", def: false },
                { t: "text", icon: "folder", label: "Video folder", path: "bars.shots.videoFolder", def: "", ghost: "Videos/Recordings" } ]) } ] },
        { head: "Apps", name: "Terminal and files", icon: "terminal", blurb: "", groups: [
            { title: "Terminal", rows: [
                { t: "toggle", icon: "auto_fix_high", label: "Terminal tunes itself", hint: "Readable colours, see-through and text size, by wallpaper and screen", path: "appearance.wallpaperTheming.tuneTerminal", def: true } ] },
            { title: "Files", rows: [
                { t: "choice", icon: "home", label: "Opens with", path: "files.start", def: "home", opts: [{ v: "home", l: "Home" }, { v: "last", l: "The last folder" }] },
                { t: "choice", icon: "left_click", label: "Open things with", path: "files.oneClick", def: false, opts: [{ v: false, l: "Two clicks" }, { v: true, l: "One click" }] },
                { t: "toggle", icon: "search", label: "Folders from the launcher open here", path: "files.launcher", def: true },
                { t: "actions", icon: "folder_open", label: "Eclipse, the file manager", acts: [{ text: "Open", cmd: ["eclipse-files"] }] } ] } ] },
        { head: "Apps", name: "Equaliser", icon: "equalizer", blurb: "The sliders are in the music panel", groups: [
            { title: "", rows: [
                { t: "toggle", icon: "equalizer", label: "Equaliser", path: "bars.eq.on", def: false },
                { t: "toggle", icon: "hearing", label: "Same sound on both sides", path: "bars.eq.mono", def: false },
                { t: "toggle", icon: "swap_horiz", label: "Swap left and right", path: "bars.eq.swap", def: false },
                { t: "actions", icon: "tune", label: "Shape the sound", acts: [{ text: "Open", cmd: ["qs", "ipc", "--pid", String(Quickshell.processId), "call", "barpopup", "open", "media"] }] } ] } ] },
        { head: "Apps", name: "Game mode", icon: "sports_esports", blurb: "Quiet and fast while you play", groups: [
            { title: "", rows: [
                { t: "toggle", icon: "play_circle", label: "Start when a game opens", hint: "And ends when it closes. The quick panel has a switch for by hand", path: "gameMode.auto", def: true },
                { t: "toggle", icon: "notifications_paused", label: "Messages wait", hint: "Urgent ones still come through. Afterwards one message says who wrote", path: "gameMode.quiet", def: true },
                { t: "toggle", icon: "animation", label: "No animations", path: "gameMode.disableAnimations", def: true },
                { t: "toggle", icon: "blur_off", label: "No blur, no moving sound bars", path: "gameMode.disableEffects", def: true },
                { t: "list", icon: "add_circle", label: "Also a game", hint: "Part of an app's name, for games that are not recognised", ghost: "Add a name, then Enter", path: "gameMode.apps" } ] } ] },
        // ---- Alerts
        { head: "Alerts", name: "Alerts", icon: "notifications", blurb: "", groups: [
            { title: "Messages", rows: [
                { t: "choice", icon: "notifications", label: "Messages appear", path: "bars.notifications.engine", opts: [{ v: "bar", l: "From the bar" }, { v: "corner", l: "Corner" }], def: "bar" } ].concat(Config.options?.bars?.notifications?.engine !== "corner" ? [] : [{ t: "choice", art: "banner", icon: "vertical_align_top", label: "Position", path: "bars.notifications.position", opts: ["top", "bottom"], def: "top" }, { t: "step", icon: "straighten", label: "Width", path: "bars.notifications.width", min: 300, max: 520, by: 20, def: 380 }]) },
            { title: "Volume pop-up", rows: [
                { t: "toggle", icon: "volume_up", label: "Show a pop-up", path: "bars.osd.enable", def: true },
                { t: "toggle", icon: "album", label: "Show the song on it", hint: "Its cover and title while music plays, instead of the speaker's name", path: "bars.osd.song", def: true },
                { t: "choice", art: "pill", icon: "vertical_align_bottom", label: "Where", path: "bars.osd.position", opts: ["bottom", "top", "side"], def: "bottom" },
                { t: "step", icon: "timer", label: "Pop-up stays for", path: "bars.osd.timeout", min: 800, max: 4000, by: 100, def: 1500, unit: " ms" } ] },
            { title: "Sounds", rows: [
                { t: "toggle", icon: "music_note", label: "Clicks and chimes", path: "bars.sounds.enable", def: true },
                { t: "slider", icon: "volume_up", label: "How loud", path: "bars.sounds.volume", def: 0.5 },
                { t: "toggle", icon: "power_settings_new", label: "Power menu and lock screen", hint: "Holding a button, lock, unlock, wrong password", path: "bars.sounds.power", def: true },
                { t: "toggle", icon: "touch_app", label: "Buttons and sliders", hint: "Also in the equaliser. None in game mode or while recording", path: "bars.sounds.taps", def: true },
                { t: "toggle", icon: "photo_camera", label: "Screenshots and recordings", hint: "None of them is in the video", path: "bars.sounds.capture", def: true } ] } ] },
        // ---- Lock and power
        { head: "Lock and power", name: "Fingerprint", icon: "fingerprint", blurb: "", groups: [
            { title: "", rows: [
                { t: "fingerprint", label: "Fingerprint reader" } ] },
            { title: "On the lock screen", rows: [
                { t: "readertiles", icon: "fingerprint", label: "How it looks", path: "bars.lock.finger", def: "classic", opts: [{ v: "classic", l: "Calm" }, { v: "ring", l: "Ring" }, { v: "scanner", l: "Scanner" }, { v: "pulse", l: "Waves" }, { v: "orbit", l: "Orbit" }, { v: "liquid", l: "Liquid" }] } ] } ] },
        { head: "Lock and power", name: "Lock screen", icon: "lock", blurb: "", groups: [
            { title: "", rows: [
                { t: "locktiles", icon: "animation", label: "How the desktop goes away", hint: "One of the ticked ones, by chance. None ticked: it just locks", path: "bars.lock.effects", def: ["wave", "shatter", "curl", "burn", "drop", "flip", "glitch"],
                    opts: [{ v: "wave", l: "Wave" }, { v: "shatter", l: "Glass" }, { v: "curl", l: "Page" }, { v: "burn", l: "Fire" }, { v: "drop", l: "Water" }, { v: "flip", l: "Tiles" }, { v: "glitch", l: "Glitch" }] },
                { t: "actions", icon: "visibility", label: "See it", hint: "The real thing, without needing your password: Enter closes it", acts: [{ text: "Show the lock screen", cmd: ["qs", "ipc", "--pid", String(Quickshell.processId), "call", "lockScreen", "pseudoLock"] }] } ] },
            { title: "On it", rows: [
                { t: "toggle", icon: "music_note", label: "Show the song", path: "bars.lock.music", def: true },
                { t: "toggle", icon: "chat", hint: "Anyone who presses a key can read them", label: "Messages", path: "lock.showNotifications", def: true },
                { t: "toggle", icon: "power_settings_new", hint: "Sleep, restart and shut down, held to confirm", label: "Power button", path: "bars.lock.power", def: true } ] },
            { title: "Login", rows: [
                { t: "toggle", icon: "login", label: "Login screen follows the wallpaper", path: "login.followWallpaper", def: true } ] } ] },
        { head: "Lock and power", name: "Power menu", icon: "power_settings_new", blurb: "", groups: [
            { title: "", rows: [
                { t: "flags", icon: "power_settings_new", label: "Buttons", path: "bars.power.hidden", def: [], opts: [{ v: "logout", l: "Log out" }, { v: "lock", l: "Lock" }, { v: "sleep", l: "Sleep" }, { v: "restart", l: "Restart" }, { v: "off", l: "Shut down" }] },
                { t: "step", icon: "timer", label: "Hold a button for", path: "bars.power.hold", min: 300, max: 1500, by: 50, def: 650, unit: " ms" } ] },
            { title: "Starting up", rows: [ { t: "boot", icon: "wb_twilight", label: "Boot screens", hint: "Your wallpaper and the eclipse from the first second to the login. Asks for your password in a terminal" } ] } ] },
        // ---- Extras: a group for each, its switch first
        { head: "Extras", name: "Extras", icon: "extension", blurb: "Bigger things, each with its own switch", groups: [
            { title: "Orbit", rows: [
                { t: "toggle", icon: "music_note", label: "Orbit, the music player", hint: "Made for Umbra. Needs Spotify Premium. Super+Shift+M opens it", path: "music.on", def: true } ] },
            { title: "Alt+Tab", rows: [
                { t: "choice", icon: "tab", label: "While you hold Alt", path: "bars.extras.tabs.look", def: "flip", opts: [{ v: "flip", l: "Circle" }, { v: "row", l: "Side by side" }, { v: "list", l: "Names" }, { v: "none", l: "Nothing" }] } ] },
            { title: "Focus", rows: [
                { t: "toggle", icon: "self_improvement", label: "Focus", hint: "Quiet minutes, from the quick panel, the tools or the launcher. The clock shows how long is left", path: "bars.extras.focus.show", def: true },
                { t: "step", icon: "timer", label: "Usual length", path: "bars.extras.focus.minutes", min: 5, max: 180, by: 5, def: 25, unit: " min" },
                { t: "toggle", icon: "notifications_paused", label: "Messages wait", hint: "Urgent ones still come through", path: "bars.extras.focus.quiet", def: true },
                { t: "toggle", icon: "wallpaper", label: "Dim the wallpaper", path: "bars.extras.focus.dim", def: true },
                { t: "toggle", icon: "coffee", label: "Keep the screen on", path: "bars.extras.focus.awake", def: true },
                { t: "toggle", icon: "bedtime", label: "Night light", path: "bars.extras.focus.night", def: false } ] },
            { title: "Time of day", rows: [
                { t: "toggle", icon: "routine", label: "Wallpaper by time of day", hint: "Changes at sunrise and sunset, with all colours. One you pick yourself stays until the next change", path: "bars.extras.day.on", def: false },
                { t: "dayslots", icon: "imagesmode", label: "Pictures", hint: "A picture or a folder for each" } ] },
            { title: "Phone", rows: [
                { t: "toggle", icon: "smartphone", label: "Phone in the left panel", hint: "Battery, ring it, send files and the clipboard. Its messages show up like all others", path: "bars.extras.phone.on", def: false } ]
                .concat(Config.options?.bars?.extras?.phone?.on ? [{ t: "phone", icon: "phonelink_setup", label: "Your phone" }] : []) } ] },
        // ---- You
        { head: "You", name: "Profile", icon: "person", blurb: "", groups: [
            { title: "", rows: [
                { t: "user", label: "You" } ] },
            { title: "Saved set-ups", rows: [
                { t: "profiles", icon: "badge", hint: "Wallpaper, colours, bar and dock together, one click to switch", label: "Profiles" } ] } ] },
        { head: "You", name: "Screen time", icon: "hourglass_bottom", blurb: "How long each app was in front", groups: [
            { title: "", rows: [
                { t: "screentime", label: "Screen time" } ] },
            { title: "", rows: [
                { t: "toggle", icon: "timer", label: "Count it", hint: "Only app names and minutes, for 30 days, on this computer", path: "screenTime.on", def: true },
                { t: "forget", icon: "delete", label: "Forget everything" } ] } ] },
        { head: "You", name: "Clock and weather", icon: "schedule", blurb: "", groups: [
            { title: "", rows: [
                { t: "choice", icon: "schedule", label: "Clock", path: "time.format", def: "hh:mm", opts: [{ v: "hh:mm", l: "24-hour" }, { v: "hh:mm:ss", l: "24-hour, seconds" }, { v: "h:mm AP", l: "12-hour" }, { v: "h:mm:ss AP", l: "12-hour, seconds" }] },
                { t: "text", icon: "location_on", hint: "A city, then Enter. Empty guesses from your connection", label: "Weather for", path: "bar.weather.city", def: "" },
                { t: "choice", icon: "thermostat", label: "Temperature", path: "bar.weather.useUSCS", def: false, opts: [{ v: false, l: "Celsius (°C)" }, { v: true, l: "Fahrenheit (°F)" }] } ] },
            { title: "Dates and time zones", rows: [
                { t: "preview", icon: "schedule", label: "Right now" },
                { t: "choice", icon: "calendar_month", label: "Short date", path: "time.shortDateFormat", def: "dd/MM", opts: ["dd/MM", "MM/dd", "dd/MM/yyyy", "MM/dd/yyyy", "yyyy/MM/dd", "yyyy-MM-dd", "d MMM", "MMM d", "ddd d"].map(f => ({ v: f, l: Qt.formatDateTime(new Date(), f) })) },
                { t: "choice", icon: "event", label: "Long date", path: "time.dateFormat", def: "ddd, dd/MM", opts: ["ddd, dd/MM", "ddd, MM/dd", "ddd, dd/MM/yyyy", "ddd, MM/dd/yyyy", "dddd, d MMMM", "dddd, MMMM d", "dddd, MMMM d, yyyy", "ddd d MMM yyyy", "yyyy-MM-dd"].map(f => ({ v: f, l: Qt.formatDateTime(new Date(), f) })) },
                { t: "list", icon: "public", hint: "Like Europe/London, then Enter", label: "World clocks", path: "desktopWidgets.worldClock.timezones", keepCase: true },
                { t: "info", icon: "language", label: "System time zone", key: "tzInfo" } ] } ] },
        { head: "You", name: "Shortcuts", icon: "keyboard", blurb: "Press one to change it", groups: [
            { title: "", rows: [
                { t: "binds", icon: "keyboard", label: "Keyboard shortcuts" } ] } ] }
    ]
}
