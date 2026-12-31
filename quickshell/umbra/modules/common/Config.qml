pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root
    property string filePath: Directories.shellConfigPath
    property alias options: configOptionsJsonAdapter
    property bool ready: false
    property int readWriteDelay: 50 // milliseconds
    property bool blockWrites: false
    
    signal configChanged()

    function flushWrites(): void {
        fileWriteTimer.stop();
        configFileView.writeAdapter();
    }

    // Read a nested option by dotted path ("a.b.c") with a fallback, for the vendored
    // iNiR widgets that use it. Reads happen inside the caller's binding, so it updates.
    function getNestedValue(nestedKey, fallback) {
        const keys = Array.isArray(nestedKey) ? nestedKey
            : typeof nestedKey === "string" ? nestedKey.split(".") : []
        if (keys.length === 0) return fallback
        let obj = root.options
        for (let i = 0; i < keys.length; ++i) {
            if (obj === undefined || obj === null) return fallback
            obj = obj[keys[i]]
        }
        return obj === undefined || obj === null ? fallback : obj
    }

    function setNestedValue(nestedKey, value) {
        let keys = [];
        if (Array.isArray(nestedKey)) {
            keys = nestedKey;
        } else if (typeof nestedKey === "string") {
            keys = nestedKey.split(".");
        } else {
            console.warn("[Config] setNestedValue called with invalid nestedKey:", nestedKey);
            return;
        }

        if (keys.length === 0) {
            console.warn("[Config] setNestedValue called with empty key");
            return;
        }
        let obj = root.options;
        let parents = [obj];

        // Traverse and collect parent objects
        for (let i = 0; i < keys.length - 1; ++i) {
            if (!obj[keys[i]] || typeof obj[keys[i]] !== "object") {
                obj[keys[i]] = {};
            }
            obj = obj[keys[i]];
            parents.push(obj);
        }

        // Convert value to correct type using JSON.parse when safe
        let convertedValue = value;
        if (typeof value === "string") {
            let trimmed = value.trim();
            if (trimmed === "true" || trimmed === "false" || !isNaN(Number(trimmed))) {
                try {
                    convertedValue = JSON.parse(trimmed);
                } catch (e) {
                    convertedValue = value;
                }
            }
        }

        obj[keys[keys.length - 1]] = convertedValue;
        root.configChanged()
    }

    Timer {
        id: fileReloadTimer
        interval: root.readWriteDelay
        repeat: false
        onTriggered: {
            configFileView.reload()
        }
    }

    Timer {
        id: fileWriteTimer
        interval: root.readWriteDelay
        repeat: false
        onTriggered: {
            configFileView.writeAdapter()
        }
    }

    FileView {
        id: configFileView
        path: root.filePath
        watchChanges: true
        blockWrites: root.blockWrites
        onFileChanged: fileReloadTimer.restart()
        onAdapterUpdated: fileWriteTimer.restart()
        onLoaded: root.ready = true
        onLoadFailed: error => {
            if (error == FileViewError.FileNotFound) {
                writeAdapter();
            }
            // Set ready even on failure so UI doesn't stay blank
            root.ready = true;
        }

        JsonAdapter {
            id: configOptionsJsonAdapter
            
            property list<string> enabledPanels: [
                "wBackground", "wStartMenu", "wPolkit", "wNotificationPopup", "wSessionScreen"
            ]
            property string panelFamily: "waffle"
            
            property JsonObject policies: JsonObject {
                property int ai: 1 // 0: No | 1: Yes | 2: Local
                property int weeb: 1 // 0: No | 1: Open | 2: Closet
            }

            property JsonObject appearance: JsonObject {
                property string theme: "auto" // Theme preset ID: "auto" for wallpaper-based, or preset name like "gruvbox-dark", "catppuccin-mocha", "custom", etc.
                property string globalStyle: "material" // "material" | "cards" | "aurora" | "inir"
                property bool extraBackgroundTint: true
                property JsonObject customTheme: JsonObject {
                    property bool darkmode: true
                    property string m3background: "#282828"
                    property string m3onBackground: "#ebdbb2"
                    property string m3surface: "#282828"
                    property string m3surfaceDim: "#1d2021"
                    property string m3surfaceBright: "#3c3836"
                    property string m3surfaceContainerLowest: "#1d2021"
                    property string m3surfaceContainerLow: "#282828"
                    property string m3surfaceContainer: "#32302f"
                    property string m3surfaceContainerHigh: "#3c3836"
                    property string m3surfaceContainerHighest: "#504945"
                    property string m3onSurface: "#ebdbb2"
                    property string m3surfaceVariant: "#504945"
                    property string m3onSurfaceVariant: "#d5c4a1"
                    property string m3inverseSurface: "#ebdbb2"
                    property string m3inverseOnSurface: "#282828"
                    property string m3outline: "#928374"
                    property string m3outlineVariant: "#665c54"
                    property string m3shadow: "#000000"
                    property string m3scrim: "#000000"
                    property string m3surfaceTint: "#fe8019"
                    property string m3primary: "#fe8019"
                    property string m3onPrimary: "#1d2021"
                    property string m3primaryContainer: "#af3a03"
                    property string m3onPrimaryContainer: "#fbd5a8"
                    property string m3inversePrimary: "#d65d0e"
                    property string m3secondary: "#b8bb26"
                    property string m3onSecondary: "#1d2021"
                    property string m3secondaryContainer: "#79740e"
                    property string m3onSecondaryContainer: "#d5c4a1"
                    property string m3tertiary: "#83a598"
                    property string m3onTertiary: "#1d2021"
                    property string m3tertiaryContainer: "#427b58"
                    property string m3onTertiaryContainer: "#d5c4a1"
                    property string m3error: "#fb4934"
                    property string m3onError: "#1d2021"
                    property string m3errorContainer: "#cc241d"
                    property string m3onErrorContainer: "#fbd5a8"
                    property string m3primaryFixed: "#fabd2f"
                    property string m3primaryFixedDim: "#d79921"
                    property string m3onPrimaryFixed: "#1d2021"
                    property string m3onPrimaryFixedVariant: "#3c3836"
                    property string m3secondaryFixed: "#b8bb26"
                    property string m3secondaryFixedDim: "#98971a"
                    property string m3onSecondaryFixed: "#1d2021"
                    property string m3onSecondaryFixedVariant: "#3c3836"
                    property string m3tertiaryFixed: "#8ec07c"
                    property string m3tertiaryFixedDim: "#689d6a"
                    property string m3onTertiaryFixed: "#1d2021"
                    property string m3onTertiaryFixedVariant: "#3c3836"
                    property string m3success: "#b8bb26"
                    property string m3onSuccess: "#1d2021"
                    property string m3successContainer: "#79740e"
                    property string m3onSuccessContainer: "#d5c4a1"
                }
                property int fakeScreenRounding: 2 // 0: None | 1: Always | 2: When not fullscreen
                property JsonObject transparency: JsonObject {
                    property bool enable: false
                    property bool automatic: true
                    property real backgroundTransparency: 0.11
                    property real contentTransparency: 0.57
                }
                property JsonObject wallpaperTheming: JsonObject {
                    property bool enableAppsAndShell: true
                    property bool enableQtApps: true
                    property bool enableTerminal: true
                    property bool tuneTerminal: true         // stronger, readable colours; see-through and text size by wallpaper and screen
                    property bool enableVesktop: true
                    property JsonObject terminalGenerationProps: JsonObject {
                        property real harmony: 0.6
                        property real harmonizeThreshold: 100
                        property real termFgBoost: 0.35
                        property bool forceDarkMode: false
                    }
                }
                property JsonObject palette: JsonObject {
                    // which of the wallpaper's colours the shell palette grows from (matugen --prefer): saturation, less-saturation, ...
                    property string prefer: "saturation"
                    property string type: "auto" // Allowed: auto, scheme-content, scheme-expressive, scheme-fidelity, scheme-fruit-salad, scheme-monochrome, scheme-neutral, scheme-rainbow, scheme-tonal-spot
                }
                property JsonObject typography: JsonObject {
                    property string mainFont: "Roboto Flex"
                    property string titleFont: "Gabarito"
                    property string monospaceFont: "JetBrainsMono Nerd Font"
                    property real sizeScale: 1.0
                    property JsonObject variableAxes: JsonObject {
                        property int wght: 300
                        property int wdth: 105
                        property int grad: 175
                    }
                }
                property string iconTheme: "" // System icon theme (tray, GTK/Qt apps)
                property string dockIconTheme: "" // Dock icon theme (overrides system for dock only)
            }

            property JsonObject performance: JsonObject {
                property bool lowPower: false
            }

            property JsonObject powerProfiles: JsonObject {
                property bool restoreOnStart: true
                property string preferredProfile: "" // "power-saver" | "balanced" | "performance"
            }

            property JsonObject lock: JsonObject {
                property bool showNotifications: true
            }

            // Second dock family (modules/dock2): style macos | pill | panel.
            // Off by default; turn off iris.dock.enable when using it.
            property JsonObject dock2: JsonObject {
                property bool enable: false
                property string style: "macos"
                property int iconSize: 44
                property bool reserve: false
                property list<string> controls: []
            }

            // Floating bars (modules/bars), off by default. `reserve` makes
            // windows stop at the bar; otherwise it floats over them.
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

            // Floating dock (modules/iris/dock). Off by default; the side dock
            // is untouched and has its own pins.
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

            property JsonObject idle: JsonObject {
                property int screenOffTimeout: 300 // seconds, 0 = disabled
                property int lockTimeout: 600 // seconds, 0 = disabled
                property int suspendTimeout: 0 // seconds, 0 = disabled
                property bool lockBeforeSleep: false
            }

            property JsonObject modules: JsonObject {
                property bool polkit: true
                property bool sessionScreen: true
                property bool wallpaperSelector: true
            }

            property JsonObject gameMode: JsonObject {
                property bool auto: true               // starts with a game
                property list<string> apps: []         // also count as a game: part of the app's name
                property bool quiet: true
                property bool disableAnimations: true
                property bool disableEffects: true
                property bool disableReloadToasts: true
                property int niriWindowListUpdateIntervalMs: 100
            }

            property JsonObject screenTime: JsonObject {
                property bool on: true
            }

            property JsonObject reloadToasts: JsonObject {
                property bool enable: true
            }

            property JsonObject audio: JsonObject {
                // Values in %
                property JsonObject protection: JsonObject {
                    // Prevent sudden bangs
                    property bool enable: true
                    property real maxAllowedIncrease: 10
                    property real maxAllowed: 100
                }
            }

            property JsonObject files: JsonObject {        // Eclipse, the file manager, reads these itself
                property string start: "home"              // home, last
                property bool oneClick: false              // one click opens
                property bool launcher: true               // folders found in the launcher open there
            }

            property JsonObject apps: JsonObject {
                property string bluetooth: "kcmshell6 kcm_bluetooth"
                property string network: "kitty -1 fish -c nmtui"
                property string networkEthernet: "kcmshell6 kcm_networkmanagement"
                property string taskManager: "missioncenter"
                property string terminal: "ghostty" // This is only for shell actions
                property string volumeMixer: `~/.config/quickshell/umbra/scripts/launch_first_available.sh "pavucontrol-qt" "pavucontrol"`
                property string discord: "discord" // Shell command to launch Discord client
                property string update: "foot -e sudo pacman -Syu" // Command to run system updates
            }

            property JsonObject background: JsonObject {
                property JsonObject widgets: JsonObject {
                    property JsonObject clock: JsonObject {
                        property bool enable: true
                        property string placementStrategy: "leastBusy" // "free", "leastBusy", "mostBusy"
                        property real x: 100
                        property real y: 100
                        property string style: "cookie" // Options: "cookie", "digital"
                        property int dim: 0 // Extra dim for clock text (0-100)
                        property JsonObject cookie: JsonObject {
                            property bool aiStyling: false
                            property int sides: 14
                            property string dialNumberStyle: "full"   // Options: "dots" , "numbers", "full" , "none"
                            property string hourHandStyle: "fill"     // Options: "classic", "fill", "hollow", "hide"
                            property string minuteHandStyle: "medium" // Options "classic", "thin", "medium", "bold", "hide"
                            property string secondHandStyle: "dot"    // Options: "dot", "line", "classic", "hide"
                            property string dateStyle: "bubble"       // Options: "border", "rect", "bubble" , "hide"
                            property bool timeIndicators: true
                            property bool hourMarks: false
                            property bool dateInClock: true
                            property bool constantlyRotate: false
                            property bool useSineCookie: false
                        }
                        property JsonObject digital: JsonObject {
                            property bool animateChange: true
                        }
                        property JsonObject quote: JsonObject {
                            property bool enable: false
                            property string text: ""
                        }
                    }
                    property JsonObject weather: JsonObject {
                        property bool enable: false
                        property string placementStrategy: "free" // "free", "leastBusy", "mostBusy"
                        property real x: 400
                        property real y: 100
                    }

                    property JsonObject mediaControls: JsonObject {
                        property bool enable: false
                        property string placementStrategy: "free" // "free", "leastBusy", "mostBusy"
                        property real x: 240
                        property real y: 240
                    }
                }
                property string wallpaperPath: ""      // always a picture; for a video its first one
                property string videoPath: ""
                property string thumbnailPath: ""
                property string fillMode: "fill" // "fill", "fit", "center", "tile"
                property bool hideWhenFullscreen: true
                property JsonObject effects: JsonObject {
                    property bool enableBlur: false
                    property int blurRadius: 32
                    property int blurStatic: 0 // 0-100, blur mínimo incluso sin ventanas
                    property int videoBlurStrength: 50
                    property int dim: 0 // 0-100 percentage (base overlay)
                    property int dynamicDim: 0 // Extra dim when there are windows on the current workspace (0-100)
                }
                property JsonObject backdrop: JsonObject {
                    property bool enable: true
                    property bool hideWallpaper: false
                    property bool useMainWallpaper: true
                    property string wallpaperPath: ""
                    property int blurRadius: 32
                    property int dim: 35 // 0-100
                    property real saturation: 1.0
                    property real contrast: 1.0
                    property bool vignetteEnabled: false
                    property real vignetteIntensity: 0.5
                    property real vignetteRadius: 0.7
                    property bool useAuroraStyle: false
                    property real auroraOverlayOpacity: 0.38
                }
                property JsonObject parallax: JsonObject {
                    property bool vertical: false
                    property bool autoVertical: false
                    property bool enableWorkspace: true
                    property real workspaceZoom: 1.07 // Relative to your screen, not wallpaper size
                    property bool enableSidebar: true
                    property real widgetsFactor: 1.2
                }
            }

            property JsonObject bar: JsonObject {
                property JsonObject autoHide: JsonObject {
                    property bool enable: false
                    property int hoverRegionWidth: 2
                    property bool pushWindows: false
                    property JsonObject showWhenPressingSuper: JsonObject {
                        property bool enable: true
                        property int delay: 140
                    }
                }
                property bool bottom: false // Instead of top
                property int cornerStyle: 0 // 0: Hug | 1: Float | 2: Plain rectangle
                property bool floatStyleShadow: true // Show shadow behind bar when cornerStyle == 1 (Float)
                property bool borderless: false // true for no grouping of items
                property string topLeftIcon: "spark" // Options: "distro" or any icon name in ~/.config/quickshell/umbra/assets/icons
                property bool showBackground: true
                property JsonObject blurBackground: JsonObject {
                    property bool enabled: false
                    property real overlayOpacity: 0.3
                }
                property bool verbose: true
                property bool vertical: false
                property JsonObject vignette: JsonObject {
                    property bool enabled: false
                    property real intensity: 0.6
                    property real radius: 0.5
                }
                property JsonObject modules: JsonObject {
                    property bool leftSidebarButton: true
                    property bool activeWindow: true
                    property bool resources: true
                    property bool media: true
                    property bool workspaces: true
                    property bool clock: true
                    property bool utilButtons: true
                    property bool battery: true
                    property bool rightSidebarButton: true
                    property bool sysTray: true
                    property bool weather: true
                }
                property JsonObject modulesPlacement: JsonObject {
                    property string resources: "start"
                    property string media: "start"
                    property string workspaces: "center"
                    property string clock: "end"
                    property string utilButtons: "end"
                    property string battery: "end"
                }
                property JsonObject modulesLayout: JsonObject {
                    // Global ordering of central bar modules.
                    // Valid ids: resources, media, workspaces, clock, utilButtons, battery
                    property list<string> order: ["resources", "media", "workspaces", "clock", "utilButtons", "battery"]
                }
                property JsonObject edgeModulesLayout: JsonObject {
                    // Ordering of side modules (left and right sections)
                    // Left side valid ids: leftSidebarButton, activeWindow
                    // Right side valid ids: rightSidebarButton, sysTray, weather
                    property list<string> leftOrder: ["leftSidebarButton", "activeWindow"]
                    property list<string> rightOrder: ["rightSidebarButton", "sysTray", "weather"]
                }
                property JsonObject resources: JsonObject {
                    property bool alwaysShowSwap: true
                    property bool alwaysShowCpu: true
                    property int memoryWarningThreshold: 95
                    property int swapWarningThreshold: 85
                    property int cpuWarningThreshold: 90
                }
                property list<string> screenList: [] // List of names, like "eDP-1", find out with 'hyprctl monitors' command
                property JsonObject utilButtons: JsonObject {
                    property bool showScreenSnip: true
                    property bool showColorPicker: false
                    property bool showMicToggle: false
                    property bool showKeyboardToggle: true
                    property bool showDarkModeToggle: true
                    property bool showPerformanceProfileToggle: false
                    property bool showScreenRecord: false
                    property bool showNotepad: true
                }
                property JsonObject tray: JsonObject {
                    property bool monochromeIcons: true
                    property bool showItemId: false
                    property bool invertPinnedItems: true // Makes the below a whitelist for the tray and blacklist for the pinned area
                    property list<string> pinnedItems: [ ]
                    property bool filterPassive: true
                }
                property JsonObject workspaces: JsonObject {
                    property string scrollBehavior: "workspace" // "workspace" or "column"
                    property bool monochromeIcons: true
                    property bool dynamicCount: true // Auto-detect workspace count (Niri)
                    property int shown: 10 // Only used when dynamicCount is false
                    property bool wrapAround: true // Cycle from last to first and vice versa
                    property int scrollSteps: 3 // Wheel steps required to switch
                    property bool showAppIcons: true
                    property bool alwaysShowNumbers: false
                    property int showNumberDelay: 300 // milliseconds
                    property list<string> numberMap: ["1", "2"] // Characters to show instead of numbers on workspace indicator
                    property bool useNerdFont: false
                }
                property JsonObject weather: JsonObject {
                    property bool enable: false
                    property bool useUSCS: false // Instead of metric (SI) units
                    property string city: ""    // empty: found from the network address
                    property int fetchInterval: 10 // minutes
                }
                property JsonObject indicators: JsonObject {
                    property JsonObject notifications: JsonObject {
                        property bool showUnreadCount: false
                    }
                }
            }

            property JsonObject battery: JsonObject {
                property int low: 20
                property int critical: 5
                property int full: 101
                property bool automaticSuspend: true
                property int suspend: 3
            }

            property JsonObject closeConfirm: JsonObject {
                property bool enabled: false
                // Only these ask first (app id contains one of them, case-insensitive); everything else closes at once.
                // A title that starts with *, • or ● (unsaved work) always asks.
                property list<string> apps: ["minecraft", "prism", "steam_app", "ghostty", "kitty", "alacritty", "foot", "wezterm", "code", "cursor", "zed", "kate", "gedit", "obs", "firefox", "chromium", "brave", "zen", "libreoffice", "gimp", "krita", "blender", "kdenlive"]
            }

            property JsonObject conflictKiller: JsonObject {
                property bool autoKillNotificationDaemons: false
                property bool autoKillTrays: false
            }

            property JsonObject dock: JsonObject {
                // Which dock shows: iris | macos | pill | panel | off
                property string kind: "iris"
                property list<string> pinnedApps: [ // IDs of pinned entries
                    "org.kde.dolphin", "kitty",]
                property list<string> ignoredAppRegexes: []
            }

            property JsonObject language: JsonObject {
                property string ui: "auto" // UI language. "auto" for system locale, or specific language code like "zh_CN", "en_US"
                property JsonObject translator: JsonObject {
                    property string engine: "auto" // Run `trans -list-engines` for available engines. auto should use google
                    // Defaults tuned for ES -> EN (American English)
                    // Codes follow what `trans` expects, e.g. "es" and "en"
                    property string targetLanguage: "en" // American English
                    property string sourceLanguage: "es" // Spanish
                }
            }

            property JsonObject light: JsonObject {
                property JsonObject night: JsonObject {
                    property bool automatic: true
                    property string from: "19:00" // Format: "HH:mm", 24-hour time
                    property string to: "06:30"   // Format: "HH:mm", 24-hour time
                    property int colorTemperature: 5000
                }
                property JsonObject antiFlashbang: JsonObject {
                    property bool enable: false
                }
            }

            property JsonObject media: JsonObject {
                // Attempt to remove dupes (the aggregator playerctl one and browsers' native ones when there's plasma browser integration)
                property bool filterDuplicatePlayers: true
            }

            property JsonObject notifications: JsonObject {
                property int timeout: 7000
                // Timeouts por urgencia (ms). 0 = no expira automáticamente
                property int timeoutLow: 5000
                property int timeoutNormal: 7000
                property int timeoutCritical: 0
                // Posición del popup de notificaciones: topCenter, center, topRight, bottomRight, topLeft, bottomLeft
                property string position: "topCenter"
                // Margen respecto a los bordes de pantalla (px)
                property int edgeMargin: 4
                // Do Not Disturb mode
                property bool silent: false
            }

            property JsonObject musicRecognition: JsonObject {
                property int timeout: 16
                property int interval: 4
            }

            property JsonObject voiceSearch: JsonObject {
                property int duration: 5
            }

            property JsonObject search: JsonObject {
                property int nonAppResultDelay: 30 // This prevents lagging when typing
                property string engineBaseUrl: "https://www.google.com/search?q="
                property list<string> excludedSites: ["quora.com", "facebook.com"]
                property bool sloppy: false // Uses levenshtein distance based scoring instead of fuzzy sort. Very weird.
                property JsonObject prefix: JsonObject {
                    property bool showDefaultActionsWithoutPrefix: true
                    property string action: "/"
                    property string app: ">"
                    property string clipboard: ";"
                    property string emojis: ":"
                    property string math: "="
                    property string shellCommand: "$"
                    property string webSearch: "?"
                }
                property JsonObject imageSearch: JsonObject {
                    property string imageSearchEngineBaseUrl: "https://lens.google.com/uploadbyurl?url="
                    property bool useCircleSelection: false
                }
            }

            property JsonObject sounds: JsonObject {
                property bool battery: false
                property bool timer: false
                property string theme: "freedesktop"
                property bool notifications: false
            }

            property JsonObject time: JsonObject {
                // https://doc.qt.io/qt-6/qtime.html#toString
                property string format: "hh:mm"
                property string shortDateFormat: "dd/MM"
                property string dateFormat: "ddd, dd/MM"
                property bool secondPrecision: false
            }
            
            property JsonObject wallpaperSelector: JsonObject {
                property bool useSystemFileDialog: false
                property string selectionTarget: "main"
            }

            property JsonObject windows: JsonObject {
                property bool showTitlebar: true // Client-side decoration for shell apps
                property bool centerTitle: true
            }

            property JsonObject hacks: JsonObject {
                property int arbitraryRaceConditionDelay: 20 // milliseconds
            }

            property JsonObject tray: JsonObject {
                property bool monochromeIcons: true
                property bool showItemId: false
                property bool invertPinnedItems: true
                property list<string> pinnedItems: [ ]
                property bool filterPassive: true
            }
            property JsonObject waffles: JsonObject {
                property JsonObject tweaks: JsonObject {
                    property bool smootherMenuAnimations: true
                    property bool switchHandlePositionFix: true
                }
                property JsonObject altSwitcher: JsonObject {
                    property string preset: "thumbnails"
                    property bool autoHide: true
                    property int autoHideDelayMs: 500
                    property bool closeOnFocus: true
                    property bool useMostRecentFirst: true
                    property int thumbnailWidth: 280
                    property int thumbnailHeight: 180
                    property real scrimOpacity: 0.4
                    property bool showOverviewWhileSwitching: false
                }
                property JsonObject background: JsonObject {
                    property string wallpaperPath: "" // Empty = use main wallpaper
                    property bool useMainWallpaper: true
                    property JsonObject effects: JsonObject {
                        property bool enableBlur: false
                        property int blurRadius: 32
                        property int blurStatic: 0
                        property int dim: 0
                        property int dynamicDim: 0
                    }
                    property JsonObject backdrop: JsonObject {
                        property bool enable: false
                        property bool hideWallpaper: false
                        property bool useMainWallpaper: true
                        property string wallpaperPath: ""
                        property int blurRadius: 32
                        property int dim: 35
                        property real saturation: 1.0
                        property real contrast: 1.0
                        property bool vignetteEnabled: false
                        property real vignetteIntensity: 0.5
                        property real vignetteRadius: 0.7
                    }
                }
                property JsonObject bar: JsonObject {
                    property bool bottom: true
                    property bool leftAlignApps: false
                    property bool monochromeIcons: false
                    property bool tintTrayIcons: false
                }
                property JsonObject sideDock: JsonObject {
                    property bool enable: true
                    property string edge: "top" // "side" (vertical, right), "top", or "bottom"
                    // Same shape as waffles.altSwitcher's autoHide/autoHideDelayMs -
                    // hidden and overlaying (exclusiveZone 0) until the cursor hits
                    // the screen edge, matching the classic auto-hide dock behavior.
                    property bool autoHide: false
                    property int autoHideDelayMs: 500
                }
                property JsonObject calendar: JsonObject {
                    property bool force2CharDayOfWeek: true
                    property string locale: ""
                }
                property JsonObject theming: JsonObject {
                    property bool useMaterialColors: true // Use Material ii colors instead of W11 grey
                    property JsonObject font: JsonObject {
                        property string family: "Noto Sans"
                        property real scale: 1.0 // Font size multiplier (0.8 - 1.5)
                    }
                }
                property JsonObject startMenu: JsonObject {
                    property string sizePreset: "normal" // mini, compact, normal, large, wide
                    property real scale: 1.0 // Start menu scale (0.8 - 1.5)
                }
                property JsonObject behavior: JsonObject {
                    property bool allowMultiplePanels: false // Allow multiple panels open at once (for screenshots)
                }
                property JsonObject workspaceNames: JsonObject {
                    // Custom workspace names, keyed by workspace index (1-based)
                    // Example: "1": "Main", "2": "Work", "3": "Gaming"
                }
                property JsonObject taskView: JsonObject {
                    property string mode: "centered" // "carousel" or "centered"
                    property bool closeOnSelect: false // Close TaskView when clicking a window
                }
            }
        }
    }
}
