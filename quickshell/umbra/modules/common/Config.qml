pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// The settings: ~/.config/umbra-shell/config.json. The file and `options` follow each other both ways, so a change in an
// editor or by a script shows at once. Only what is declared below is kept: anything else in the file goes with the next
// change made here.
Singleton {
    id: root
    property alias options: all
    property bool ready: false

    FileView {
        id: file
        path: Directories.shellConfigPath
        watchChanges: true
        onFileChanged: read.restart()
        onAdapterUpdated: write.restart()
        onLoaded: root.ready = true
        // without a file, or with a broken one, everything stands as below; only a missing one is written
        onLoadFailed: error => { if (error === FileViewError.FileNotFound) writeAdapter(); root.ready = true }
        adapter: all
    }
    // editors write in several goes, and one click may change several settings
    Timer { id: read; interval: 50; onTriggered: file.reload() }
    Timer { id: write; interval: 50; onTriggered: file.writeAdapter() }
    function flushWrites(): void { write.stop(); file.writeAdapter() }

    // By a path in words ("bars.top.height"), for the settings window. Read inside a binding, it follows changes.
    function getNestedValue(path: string, fallback: var): var { return path.split(".").reduce((o, key) => o?.[key], all) ?? fallback }
    function setNestedValue(path: string, value: var): void {
        const keys = path.split("."), last = keys.pop(), home = keys.reduce((o, key) => o?.[key], all)
        if (home && last in home) home[last] = value
        else console.warn("[Config] there is no setting called", path)
    }

    JsonAdapter {
        id: all

        // which big parts run at all
        property list<string> enabledPanels: ["wBackground", "wStartMenu", "wPolkit", "wNotificationPopup", "wSessionScreen"]
        property JsonObject modules: JsonObject { property bool polkit: true }

        // The bar and what hangs from it (modules/bars).
        property JsonObject bars: JsonObject {
            // Settings > Look. The theme is "wallpaper" or a file in themes/.
            property string theme: "wallpaper"
            property string motion: "liquid"           // liquid, quick, off
            property JsonObject glass: JsonObject {
                property string style: "frosted"       // clear, frosted, dark
                property string tint: "theme"          // theme, clear, black, white, accent
                property bool blur: true
                property int rim: 100                  // light on the edge, %
                property int bend: 100                 // how far the lock screen and power menu bend the picture, %
            }
            property JsonObject wallpaper: JsonObject { // Settings > Look > Wallpaper
                property string transition: "random"   // or one of WallpaperState.kinds
                property string speed: "normal"        // slow, normal, fast
                property string glass: "clear"         // behind the picker: clear, frosted, dark
                property int dark: 25                  // and how dark, %
                property string size: "medium"         // small, medium, large
                property string match: "any"           // a picture has several colours: any of them, or the main one
                property bool numbers: true            // on the colours
                property bool video: true
                property bool battery: true            // pause videos on battery
            }
            property JsonObject shape: JsonObject {
                property int corners: 100              // %
                property int text: 100                 // %
                property string font: ""               // empty: the terminal's
            }
            property JsonObject extras: JsonObject {   // Settings > Extras: each off costs nothing
                property JsonObject tabs: JsonObject { property string look: "flip" }      // Alt+Tab: flip, row, list or none
                property JsonObject focus: JsonObject {
                    property bool show: true
                    property int minutes: 25
                    property bool quiet: true
                    property bool dim: true
                    property bool awake: true
                    property bool night: false
                }
                property JsonObject phone: JsonObject {
                    property bool on: false
                    property string device: ""         // which one, when several are paired
                }
                property JsonObject day: JsonObject {  // wallpapers by time of day: a picture or a folder each
                    property bool on: false
                    property string morning: ""
                    property string day: ""
                    property string evening: ""
                    property string night: ""
                }
            }
            property JsonObject song: JsonObject {     // the song in the left pill
                property bool cover: true
                property bool bars: true
                property bool title: true
            }
            property JsonObject eq: JsonObject {       // the equaliser in the music panel
                property bool lightning: true       // from slider to slider when a preset is picked
                property bool on: false
                property list<real> bands: [0, 0, 0, 0, 0, 0, 0, 0, 0, 0]   // dB, 31 Hz to 16 kHz
                property int balance: 0                // -100 left, 100 right
                property bool mono: false
                property bool swap: false
            }
            property JsonObject lock: JsonObject {
                // how the desktop gives way: one of these by chance, none for no effect
                property list<string> effects: ["wave", "shatter", "curl", "burn", "drop", "flip", "glitch"]
                property string finger: "classic"      // the reader: classic, ring, scanner, pulse, orbit, liquid
                property bool music: true
                property bool power: true
            }
            property JsonObject power: JsonObject {
                property int hold: 650                 // ms a button is held before it acts
                property list<string> hidden: []
            }
            property JsonObject shots: JsonObject {
                property string release: "done"        // letting go of the mouse: done (copy and save), copy, tools
                property bool shotPointer: false       // the pointer in pictures
                property string action: "copy"         // with the tools, what Space and Enter do: copy, save
                property string folder: ""             // empty: Pictures/Screenshots
                // recordings
                property bool sound: true              // with what the speakers play
                property bool mic: false               // with the microphone
                property bool pointer: true
                property int fps: 30                   // 24, 30, 60, 120, never more than the screen shows
                property string quality: "good"        // small, good, very, best
                property real soundLevel: 1            // how loud each is in the video
                property real micLevel: 1
                property string micName: ""            // empty: the one in use
                property bool pill: false              // buttons on the screen while it is recorded; the bar has them anyway
                property string pillEdge: "top"        // where they were left
                property real pillAt: 0.27
                property bool countdown: true
                property string recordMode: "screen"   // what the capture panel records: screen, window, area
                property bool replay: false            // keeps the last moments of the screen in memory (Alt+F10 saves them)
                property int replayLength: 120         // seconds
                property string videoFolder: ""        // empty: where OBS saves, or Videos/Recordings
            }
            property JsonObject today: JsonObject {
                property bool calendar: false          // the month and its events, beside the weather
                property list<string> order: ["calendar", "ring", "weather"]
                property list<string> facts: ["feels", "wind", "humidity", "rain"]
            }
            // how dark the clear glass of the panels is, in percent; 100 is solid
            property int glassTint: 65
            property JsonObject notifications: JsonObject {
                property string engine: "bar"          // bar (opens the middle tab), corner, waffle
                property string position: "top"
                property int width: 380
                property list<string> rules: ["Spotify|mute"]
            }
            // The desktop widget board: grid size in px (0 = none), automatic locking to it, and whether it is drawn.
            property JsonObject board: JsonObject {
                property int grid: 32
                property bool snap: true
                property bool showGrid: true
            }
            // Side panels: the pointer resting on the screen edge opens the quick panel; sections of the right panel remember open/closed.
            property JsonObject osd: JsonObject {
                // The pill that confirms volume, brightness, mic, caps/num lock, layout and play/pause.
                property bool enable: true
                property bool song: true               // the song that plays, on the volume pill
                property string position: "bottom"
                property int timeout: 1500
            }
            property JsonObject sounds: JsonObject {
                // The shell's own sounds (read by the sound service); Settings has the switch and the volume.
                property bool enable: true
                property real volume: 0.5
                property bool taps: true              // buttons and sliders
                property bool power: true              // the power menu and the lock screen
                property bool capture: true            // screenshots and recordings
            }
            // frosted-glass popups and plates (off: solid cards)
            property JsonObject clipboard: JsonObject {
                // Text snippets kept at the top of the clipboard palette.
                property list<string> pinned: []
            }
            property JsonObject sidebars: JsonObject {
                property bool edgeHover: true
                property bool touchEdges: true          // swipe in from the sides and the bottom (only with a touchscreen)
                property string edgeSide: "both"
                property list<string> expanded: ["notifications"]
                // set once after the sections were collapsed by default (the saved list from before is dropped one time)
                property bool collapsedV2: false
                // Right panel: section order and the ones switched off (names as in RightSections).
                property list<string> rightOrder: []
                property list<string> leftOrder: []
                property list<string> rightHidden: []
                property list<string> leftHidden: []
                property list<string> pinned: []        // desktop widgets that also stand in the right panel
                property bool edgeOverWindows: false    // the edges open their panel even while a window covers them
            }
            property list<string> shortcuts: []         // apps ("app:id"), folders, files and links
            property JsonObject top: JsonObject {
                property bool enable: false
                property int height: 36
                // Off: the bar is always there. On: it slides away and returns when the pointer rests on the top edge.
                property bool autoHide: false
                // Slide away only when a fullscreen window and an ordinary one share the workspace.
                property bool smartHide: true
                // The pointer has to rest on the top edge before the bar slides in; off = only the `bar` IPC brings it back.
                property bool revealOnHover: true
                // The focused window's title in the left group. Off: titles can show private chats.
                property bool showFocus: false
                property bool showTools: true
                // Which block sits in which box (Edit bar in Settings): left, middle, right or hidden.
                property list<string> layoutLeft: ["left", "media", "workspaces"]
                property list<string> layoutMiddle: ["timedate"]
                property list<string> layoutRight: ["sysmon", "cpuram", "info", "tray", "dnd", "clip", "wifi", "bt", "vol", "bat"]
                property list<string> layoutHidden: ["focus", "vis"]
                // Single items inside the Info and Status blocks.
                // tabs (three tabs hanging from the top edge) or strip (the same on one full-width bar)
                property string look: "tabs"
                // The status blocks: icons (plain icons and rings, one plate per cluster) or pills (accent pills
                // with their value, all on one plate).
                property string statusStyle: "icons"
                // The wifi pill: the network's name, or just On.
                property bool wifiName: true
                // The clock: caelestia (date tile), classic (time over date), material or badge.
                property string clockStyle: "caelestia"
                property bool clockShowDate: true
                property bool showCpu: true
                property bool showMemory: true
                property bool showGpu: true
                property bool showWeather: true
                property bool showBluetooth: true
                property bool showBattery: true
                property bool showVolume: true
                property bool showNetwork: true
                property bool showBell: true
                property string workspaceStyle: "pills"
                property bool trayHidePinned: false
                // Tray ids kept out of the bar (still listed in the tray popup) and how many icons show before the overflow button.
                property list<string> trayHidden: []
                property int trayMax: 6
                property list<string> controls: ["brightness", "dnd"]
                property int margin: 8
                property bool reserve: true
            }
            property JsonObject side: JsonObject {
                property bool enable: false
                property int width: 44
                property list<string> controls: ["brightness", "dnd"]
                property int margin: 8
                property bool reserve: false
            }
        }

        // The dock (modules/dock), and a few settings that came with it.
        property JsonObject iris: JsonObject {
            // Settings > Colours: the scheme (auto, dark, ink, light) and whether the palette follows the wallpaper.
            property JsonObject appearance: JsonObject {
                property string scheme: "auto"
            }
            property bool wallust: true
            // Apps the launcher leaves out of its list (substrings of the entry id or name, any case). They are
            // still found by typing their name, and pinned ones always show.
            property JsonObject launcher: JsonObject {
                property list<string> recent: []
                property list<string> hidden: ["qt assistant", "qt linguist", "qt widgets designer", "qt d-bus viewer", "qt v4l2", "avahi", "bssh", "bvnc", "openjdk", "hardware locality", "lstopo", "kvantum", "qt5 settings", "qt6 settings", "bulk rename", "cmake", "mcontrolcenter", "btop", "htop", "yazi", "pandl", "alloy", "thunar preferences", "vim", "xclicker", "mpv media"]
            }
            property JsonObject dock: JsonObject {
                property bool enable: false
                property string style: "tiles"         // tiles (out of the edge), classic (floats)
                property JsonObject cava: JsonObject {
                    property bool enable: true
                    property string style: "wave"      // wave (above the dock), inside
                }
                property list<string> controls: []
                property string edge: "bottom"
                property bool launcher: true
                property bool autoHide: true
                property int iconSize: 40
                property bool notch: false
                property string material: "inherit"
                property bool magnification: true
                property int magnifySize: 150
                property bool badges: true
                property bool reorder: true
                property string arrange: "pinned"
                property list<string> pinnedApps: ["firefox", "vesktop", "spotify", "steam", "obsidian"]
            }
        }

        // Floating cards on the wallpaper. Each has an on/off switch and
        // a corner anchor ("topLeft", "bottomRight", "centerLeft", ...)
        // with pixel margins from that corner.
        property JsonObject desktopWidgets: JsonObject {
            property bool showWeatherCity: false
            // per-card size steps, "name|factor" (small 0.8, medium 1, large 1.25); a card not listed is medium
            property list<string> scales: []
            property JsonObject media: JsonObject {
                property bool enable: false
                property string anchor: "topLeft"
                property int mx: 80
                property int my: 110
            }
            property JsonObject clock: JsonObject {
                property bool enable: false
                property string anchor: "bottomLeft"
                property int mx: 80
                property int my: 60
            }
            property JsonObject weather: JsonObject {
                property bool enable: false
                property string anchor: "bottomLeft"
                property int mx: 264
                property int my: 60
            }
            property JsonObject rings: JsonObject {
                property bool enable: false
                property string anchor: "bottomRight"
                property int mx: 74
                property int my: 252
            }
            property JsonObject greeting: JsonObject {
                property bool enable: false
                property string anchor: "bottomRight"
                property int mx: 60
                property int my: 60
            }
            property JsonObject calendar: JsonObject {
                property bool enable: false
                property string anchor: "bottomLeft"
                property int mx: 80
                property int my: 260
            }
            property JsonObject wind: JsonObject {
                property bool enable: false
                property string anchor: "bottomLeft"
                property int mx: 264
                property int my: 60
            }
            property JsonObject agenda: JsonObject {
                property bool enable: false
                property string anchor: "topLeft"
                property int mx: 80
                property int my: 320
            }
            property JsonObject cookieClock: JsonObject {
                property bool enable: false
                property string anchor: "centerRight"
                property int mx: 120
                property int my: -120
            }
            property JsonObject pixelClock: JsonObject {
                property bool enable: false
                property string anchor: "centerRight"
                property int mx: 80
                property int my: 120
            }
            property JsonObject stackedClock: JsonObject {
                property bool enable: false
                property string anchor: "centerLeft"
                property int mx: 420
                property int my: -120
            }
            property JsonObject shape: JsonObject {
                property bool enable: false
                property string anchor: "centerLeft"
                property int mx: 420
                property int my: 120
            }
            property JsonObject visualizer: JsonObject {
                property bool enable: false
                property string anchor: "bottomLeft"
                property int mx: 500
                property int my: 60
            }
            property JsonObject controls: JsonObject {
                property bool enable: false
                property string anchor: "topRight"
                property int mx: 80
                property int my: 110
            }
            property JsonObject date: JsonObject {
                property bool enable: false
                property string anchor: "topRight"
                property int mx: 480
                property int my: 110
            }
            property JsonObject day: JsonObject {
                property bool enable: false
                property string anchor: "topRight"
                property int mx: 480
                property int my: 310
            }
            property JsonObject battery: JsonObject {
                property bool enable: false
                property string anchor: "topLeft"
                property int mx: 500
                property int my: 110
            }
            property JsonObject uptime: JsonObject {
                property bool enable: false
                property string anchor: "topLeft"
                property int mx: 500
                property int my: 310
            }
            property JsonObject worldClock: JsonObject {
                property bool enable: false
                property string anchor: "centerRight"
                property int mx: 480
                property int my: 0
                property list<string> timezones: ["America/New_York", "Europe/London", "Asia/Tokyo"]
            }
            property JsonObject todo: JsonObject {
                property bool enable: false
                property string anchor: "centerLeft"
                property int mx: 80
                property int my: 0
            }
            property JsonObject notes: JsonObject {
                property bool enable: false
                property string anchor: "centerLeft"
                property int mx: 420
                property int my: 0
                property string text: ""
            }
            property JsonObject lyrics: JsonObject {
                property bool enable: false
                property string anchor: "centerLeft"
                property int mx: 760
                property int my: 0
            }
            property JsonObject timer: JsonObject {
                property bool enable: false
                property string anchor: "centerRight"
                property int mx: 80
                property int my: 0
            }
            property JsonObject shortcuts: JsonObject {
                property bool enable: false
                property string anchor: "bottomRight"
                property int mx: 60
                property int my: 60
            }
        }

        // The music client's own Spotify app: each person makes a free one at developer.spotify.com and pastes its
        // client ID here (it lives in the user's config, never in the repo).
        property JsonObject music: JsonObject {
            property bool on: true              // Orbit at all: off, it is not loaded and the launcher leaves it out
            property string clientId: ""
            // "app" drives the Spotify desktop app; "echo" plays through librespot (a small player, Spotify app can stay closed)
            property string engine: "app"
            property string discordId: ""       // shows the song on your Discord profile; empty: off
        }

        // The SDDM login screen (sddm/umbra-login). On: every wallpaper change copies the wallpaper and its colours there.
        property JsonObject login: JsonObject {
            property bool followWallpaper: true
        }

        // The accent: empty follows the wallpaper, a hex colour overrides it everywhere the bar's colours reach.
        property JsonObject colours: JsonObject {
            property string accent: ""
        }

        property JsonObject account: JsonObject {
            // Absolute path to a profile picture; empty falls back to
            // AccountsService / ~/.face, then the first letter.
            property string avatar: ""
            // The name shown in settings; empty uses the login name.
            property string name: ""
        }

        property JsonObject files: JsonObject {        // Eclipse, the file manager, reads these itself
            property string start: "home"              // home, last
            property bool oneClick: false              // one click opens
            property bool launcher: true               // folders found in the launcher open there
        }

        property JsonObject closeConfirm: JsonObject {
            property bool enabled: false
            // Only these ask first (app id contains one of them, case-insensitive); everything else closes at once.
            // A title that starts with *, • or ● (unsaved work) always asks.
            property list<string> apps: ["minecraft", "prism", "steam_app", "ghostty", "kitty", "alacritty", "foot", "wezterm", "code", "cursor", "zed", "kate", "gedit", "obs", "firefox", "chromium", "brave", "zen", "libreoffice", "gimp", "krita", "blender", "kdenlive"]
        }

        // Which dock shows: iris (modules/dock) or off
        property JsonObject dock: JsonObject { property string kind: "iris" }

        property JsonObject background: JsonObject {
            property string wallpaperPath: ""              // always a picture; for a video its first one
            property string videoPath: ""
            property string thumbnailPath: ""
        }

        // Read by scripts/colors, which works out the colours of everything outside the shell.
        property JsonObject appearance: JsonObject {
            property string iconTheme: ""                  // empty: the desktop's own
            property JsonObject palette: JsonObject {
                property string prefer: "saturation"       // which of the wallpaper's colours the palette grows from (matugen --prefer)
                property string type: "auto"               // or one of matugen's schemes
            }
            property JsonObject wallpaperTheming: JsonObject {
                property bool enableAppsAndShell: true
                property bool enableQtApps: true
                property bool enableVesktop: true
                property bool enableTerminal: true
                property bool tuneTerminal: true           // stronger, readable colours; see-through and text size by wallpaper and screen
                property JsonObject terminalGenerationProps: JsonObject {
                    property real harmony: 0.6
                    property real harmonizeThreshold: 100
                    property real termFgBoost: 0.35
                    property bool forceDarkMode: false
                }
            }
        }

        property JsonObject bar: JsonObject {
            property JsonObject weather: JsonObject {
                property bool enable: false
                property bool useUSCS: false               // Fahrenheit and miles
                property string city: ""                   // empty: found from the network address
                property int fetchInterval: 10             // minutes
            }
        }

        property JsonObject time: JsonObject {             // https://doc.qt.io/qt-6/qtime.html#toString
            property string format: "hh:mm"
            property string dateFormat: "ddd, dd/MM"
            property string shortDateFormat: "dd/MM"
            property bool secondPrecision: false
        }

        property JsonObject notifications: JsonObject {
            property bool silent: false
            property int timeoutLow: 5000                  // ms; 0 stays until it is dealt with
            property int timeoutNormal: 7000
            property int timeoutCritical: 0
        }
        property JsonObject lock: JsonObject { property bool showNotifications: true }
        property JsonObject reloadToasts: JsonObject { property bool enable: true }
        property JsonObject conflictKiller: JsonObject {   // programs in the shell's way are stopped without asking
            property bool autoKillNotificationDaemons: false
            property bool autoKillTrays: false
        }

        property JsonObject sounds: JsonObject {           // the desktop's own sounds; the shell's are in bars.sounds
            property string theme: "freedesktop"
            property bool battery: false
            property bool timer: false
            property bool notifications: false
        }
        property JsonObject audio: JsonObject {
            property JsonObject protection: JsonObject {   // of your ears, in %
                property bool enable: true
                property real maxAllowed: 100
                property real maxAllowedIncrease: 10       // at once
            }
        }
        property JsonObject media: JsonObject { property bool filterDuplicatePlayers: true }

        property JsonObject light: JsonObject {
            property JsonObject night: JsonObject {
                property bool automatic: true
                property string from: "19:00"
                property string to: "06:30"
                property int colorTemperature: 5000
            }
        }
        property JsonObject idle: JsonObject {             // seconds; 0 is never
            property int screenOffTimeout: 300
            property int lockTimeout: 600
            property int suspendTimeout: 0
            property bool lockBeforeSleep: false
        }
        property JsonObject battery: JsonObject {          // %
            property int low: 20
            property int critical: 5
            property int full: 101
            property bool automaticSuspend: true
            property int suspend: 3
        }
        property JsonObject performance: JsonObject { property bool lowPower: false }
        property JsonObject powerProfiles: JsonObject {
            property bool restoreOnStart: true
            property string preferredProfile: ""           // power-saver, balanced, performance
        }
        property JsonObject gameMode: JsonObject {
            property bool auto: true                       // starts with a game
            property list<string> apps: []                 // also count as a game: part of the app's name
            property bool quiet: true
            property bool disableAnimations: true
            property bool disableEffects: true
            property bool disableReloadToasts: true
            property int niriWindowListUpdateIntervalMs: 100
        }
        property JsonObject screenTime: JsonObject { property bool on: true }

        property JsonObject apps: JsonObject { property string terminal: "ghostty" }
        property JsonObject language: JsonObject {
            property JsonObject translator: JsonObject {   // codes as `trans` wants them
                property string sourceLanguage: "es"
                property string targetLanguage: "en"
            }
        }
        property JsonObject search: JsonObject {
            property string engineBaseUrl: "https://www.google.com/search?q="
            property list<string> excludedSites: ["quora.com", "facebook.com"]
        }
    }
}
