pragma Singleton
pragma ComponentBehavior: Bound

import qs.modules.common
import qs.services
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io

Singleton {
    id: root
    property bool barOpen: true
    property bool crosshairOpen: false
    property bool sidebarLeftOpen: false
    property bool sidebarRightOpen: false
    property bool mediaControlsOpen: false
    property bool osdBrightnessOpen: false
    property bool osdVolumeOpen: false
    property bool osdMediaOpen: false
    property string osdMediaAction: "play" // "play", "pause", "next", "previous"
    property bool oskOpen: false
    property bool overlayOpen: false
    property bool overviewOpen: false
    property bool altSwitcherOpen: false
    property bool screenLocked: false
    property bool screenLockContainsCharacters: false
    property bool screenUnlockFailed: false
    property bool sessionOpen: false
    property bool superDown: false
    property bool superReleaseMightTrigger: true
    property bool wallpaperSelectorOpen: false
    // Selection targets: "main", "backdrop", "waffle", "waffle-backdrop"
    property string wallpaperSelectionTarget: "main"
    onWallpaperSelectorOpenChanged: {
        // Reset selection target when selector closes without selection
        if (!wallpaperSelectorOpen) {
            wallpaperSelectionTarget = "main";
            // Also reset Config target if it was set
            if (Config.options?.wallpaperSelector?.selectionTarget && 
                Config.options.wallpaperSelector.selectionTarget !== "main") {
                Config.options.wallpaperSelector.selectionTarget = "main";
            }
        }
    }
    property bool cheatsheetOpen: false
    property bool workspaceShowNumbers: false
    property var activeTaskViewMenu: null  // Track which WindowThumbnail has its menu open
    // Waffle-specific states
    property bool searchOpen: false
    // Orbit (the music window) is opened from inside the shell, not by starting another process
    property int musicRequest: 0

    onSidebarRightOpenChanged: {
        if (GlobalStates.sidebarRightOpen) {
            Notifications.timeoutAll();
            Notifications.markAllRead();
        }
    }

    property real screenZoom: 1
    onScreenZoomChanged: {
        // Niri doesn't have native zoom support like Hyprland's cursor:zoom_factor
        // The IPC handler still works but zoom is Hyprland-only for now
        if (!CompositorService.isHyprland)
            return;
        Quickshell.execDetached(["hyprctl", "keyword", "cursor:zoom_factor", root.screenZoom.toString()]);
    }
    Behavior on screenZoom {
        animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
    }

    Loader {
        active: CompositorService.isHyprland
        sourceComponent: GlobalShortcut {
            name: "workspaceNumber"
            description: "Hold to show workspace numbers, release to show icons"

            onPressed: {
                root.superDown = true
            }
            onReleased: {
                root.superDown = false
            }
        }
    }

    IpcHandler {
		target: "zoom"

		function zoomIn(): void {
            screenZoom = Math.min(screenZoom + 0.4, 3.0)
        }

        function zoomOut(): void {
            screenZoom = Math.max(screenZoom - 0.4, 1)
        }
	}

    // For the vendored iRiS cards (modules/iris)
    property bool widgetEditMode: false

    // Floating dock (modules/iris/dock). The edit/bubble parts of the original
    // are not ported; these stay at their idle values so the dock reads them.
    property bool irisEdit: false
    property string irisEditTarget: ""
    property string irisEditSelection: ""
    property bool irisDockShown: false
    property var irisDockMenuRequest: null
    property var irisDockBody: ({})
    property var irisDockSlide: null
    property bool irisBubbleDrag: false
    property bool settingsOpen: false
    property bool focusMode: false             // DND, caffeine and night light on; bar and dock tucked away
    // Bar popup: { kind, x } or null. Opened by a bar item, drawn by BarPopupHost.
    property var barPopup: null
    property var irisAbsorbed: ({})
    property bool controlPanelOpen: false
    property string sidebarLeftPresentationOutput: ""
    property string sidebarRightPresentationOutput: ""
    function quietIrisLevels(): void {}
    property var focusedScreen: null
    property bool shellEntryReady: true
    function openSettings(): void {}
}
