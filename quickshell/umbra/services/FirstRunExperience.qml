pragma Singleton

import qs.modules.common
import qs.modules.common.functions
import Quickshell
import Quickshell.Io

Singleton {
    id: root
    property string firstRunFilePath: `${Directories.state}/user/first_run.txt`
    property string firstRunFileContent: "This file is just here to confirm you've been greeted :>"
    property string firstRunNotifSummary: "Welcome!"
    property string firstRunNotifBody: "Hit Super+/ for a list of keybinds"
    property string defaultWallpaperPath: FileUtils.trimFileProtocol(`${Directories.pictures}/Wallpapers/Colours/Pink/sunset-lake-chapel.jpg`)
    property string welcomeQmlPath: FileUtils.trimFileProtocol(Quickshell.shellPath("welcome.qml"))

    function load() {
        firstRunFileView.reload()
    }

    function enableNextTime() {
        Quickshell.execDetached(["/usr/bin/rm", "-f", root.firstRunFilePath])
    }
    function disableNextTime() {
        firstRunFileView.setText(root.firstRunFileContent)
    }

    function handleFirstRun(): void {
        // a wallpaper already in the config (install.sh puts one there) wins over the default
        const chosen = Config.options?.background?.wallpaperPath ?? ""
        Quickshell.execDetached([Directories.wallpaperSwitchScriptPath, chosen !== "" ? chosen : root.defaultWallpaperPath])
        Quickshell.execDetached(["/usr/bin/qs", "-p", root.welcomeQmlPath])
    }

    FileView {
        id: firstRunFileView
        path: Qt.resolvedUrl(firstRunFilePath)
        onLoadFailed: (error) => {
            if (error == FileViewError.FileNotFound) {
                firstRunFileView.setText(root.firstRunFileContent)
                root.handleFirstRun()
            }
        }
    }
}
