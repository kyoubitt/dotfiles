pragma Singleton
import QtQuick
import Quickshell

// Where the launcher keeps its files: the scripts next to it and a cache folder for the last tab.
QtObject {
    readonly property string qsDir: Quickshell.shellPath("modules")
    readonly property string umbraDir: Quickshell.shellPath("modules/bars/core")     // the shaders live with the bar parts
    function getCacheDir(name: string): string {
        const dir = Quickshell.env("HOME") + "/.cache/umbra-" + name
        Quickshell.execDetached(["mkdir", "-p", dir])
        return dir
    }
}
