//@ pragma NativeTextRendering
//@ pragma Env QS_NO_RELOAD_POPUP=1
//@ pragma Env QT_LOGGING_RULES=quickshell.dbus.properties=false
//@ pragma Env QT_QUICK_CONTROLS_STYLE=Basic
//@ pragma Env QT_QUICK_FLICKABLE_WHEEL_DECELERATION=10000
//@ pragma Env QT_SCALE_FACTOR=1

import qs.modules.common
import qs.modules.closeConfirm
import qs.modules.lockScreen
import qs.modules.bars as BarsModule
import qs.modules.music as MusicModule
import qs.modules.dock
import qs.modules.wallpaper as WallpaperModule
import qs.modules.launcher as LauncherModule
import qs.modules.polkit
import qs.modules.sessionScreen
import qs.modules.toasts
import qs.modules.clash

import QtQuick
import Quickshell
import Quickshell.Io
import qs.services

ShellRoot {
    // Frees the JavaScript garbage the popups and widgets leave behind, so the shell does not sit on it.
    Timer { interval: 90000; repeat: true; running: true; onTriggered: gc() }

    id: root

    // Force singleton instantiation
    property var _idleService: Idle
    property var _gameModeService: GameMode
    property var _screenTimeService: ScreenTime
    property var _windowPreviewService: WindowPreviewService
    property var _weatherService: Weather
    property var _shades: WallpaperShades
    property var _focus: Focus             // may have to carry on, or tidy up, after a restart
    // extras: not even made while they are off
    property var _phone: Config.options?.bars?.extras?.phone?.on ? Phone : null
    property var _dayWallpaper: Config.options?.bars?.extras?.day?.on ? DayWallpaper : null

    Component.onCompleted: {
        void NightLight.active;
        MusicModule.Playback.ping();      // Orbit's player object exists from the start, so the bar can show its last song
    }

    Connections {
        target: Config
        function onReadyChanged() {
            if (Config.ready) {
                Qt.callLater(() => Restore.start());
            }
        }
    }

    // === Panel Loaders ===
    // The wallpaper window is always there so overview/backdrop blur can render.
    LazyLoader {
        active: Config.ready && (Config.options?.enabledPanels ?? []).includes("wBackground")
        component: WallpaperModule.Wallpaper {}
    }

    LazyLoader {
        active: Config.ready && (Config.options?.enabledPanels ?? []).includes("wBackground")
        component: WallpaperModule.OverviewBackdrop {}
    }

    // Start menu (application launcher) - handles IPC target "search"
    LazyLoader {
        active: Config.ready && (Config.options?.enabledPanels ?? []).includes("wStartMenu")
        component: LauncherModule.LauncherHost {}
    }

    // Polkit authentication dialog
    LazyLoader {
        active: Config.ready && (Config.options?.enabledPanels ?? []).includes("wPolkit")
        component: Polkit {}
    }

    // Super+Esc: all workspaces as cards (its window exists only while it is open)

    // Close confirmation dialog (always loaded, handles IPC)
    LazyLoader { active: Config.ready; component: CloseConfirm {} }

    // Floating bars (modules/bars), each behind its own switch.
    // The music client (its window exists only while open).
    LazyLoader { active: Config.ready && (Config.options?.music?.on ?? true); component: MusicModule.MusicWindow {} }

    LazyLoader {
        active: Config.ready && (Config.options?.bars?.top?.enable ?? false)
        component: BarsModule.TopBar {}
    }
    LazyLoader {
        active: Config.ready && (Config.options?.dock?.kind ?? "iris") !== "off" && (Config.options?.iris?.dock?.enable ?? false)
        component: Dock {}
    }

    // Session/power menu (toggle via IPC / keybind)
    LazyLoader {
        active: Config.ready && (Config.options?.enabledPanels ?? []).includes("wSessionScreen")
        component: SessionScreen {}
    }

    Toasts {}
    LazyLoader { active: Config.ready; component: Clashes {} }

    // Native lock screen (WlSessionLock + PamContext) - always instantiated,
    // never behind a LazyLoader: the compositor leaves the screen
    // permanently blanked if this is destroyed while locked.
    LockScreen {}
    LockWarm {}
}
