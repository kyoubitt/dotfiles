pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Services.UPower
import qs.modules.common

// What other programs forget and the settings remember: the power profile and the icon theme.
Singleton {
    id: root
    property bool done: false
    readonly property var names: ({ [PowerProfile.PowerSaver]: "power-saver", [PowerProfile.Balanced]: "balanced", [PowerProfile.Performance]: "performance" })

    function start(): void {
        const wanted = Config.options.powerProfiles, icons = Config.options.appearance.iconTheme
        for (const p in names) if (wanted.restoreOnStart && names[p] === wanted.preferredProfile && (Number(p) !== PowerProfile.Performance || PowerProfiles.hasPerformanceProfile)) PowerProfiles.profile = Number(p)
        done = true
        // a shell without a picture yet
        if (!Config.options.background.wallpaperPath) Wallpapers.apply(Directories.pictures + "/Wallpapers/Colours/Pink/sunset-lake-chapel.jpg")
        // for GTK, and for KDE's programs where there are any
        if (icons) Quickshell.execDetached(["sh", "-c", 'gsettings set org.gnome.desktop.interface icon-theme "$1"; command -v kwriteconfig6 > /dev/null && exec kwriteconfig6 --file kdeglobals --group Icons --key Theme "$1"', "sh", icons])
    }
    Connections {
        target: PowerProfiles
        function onProfileChanged(): void { if (root.done) Config.setNestedValue("powerProfiles.preferredProfile", root.names[PowerProfiles.profile]) }
    }
}
