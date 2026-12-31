pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common

// The wallpaper in use, and the way to another one.
Singleton {
    id: root

    readonly property string effectiveWallpaperUrl: Config.options?.background?.wallpaperPath ? "file://" + Config.options.background.wallpaperPath.replace("file://", "") : ""
    readonly property bool applying: Palettes.waiting !== ""

    // a video's picture, as switchwall.sh names it; a picture is its own
    function stillOf(path: string): string {
        return /\.(mp4|webm|mkv)$/i.test(path) ? Directories.genericCache + "/umbra/video-stills/" + Qt.md5(path) + ".jpg" : path
    }
    function apply(path: string): void {
        if (path === "") return
        // colours seen before are shown at once, the script brings the rest. It keeps the order itself when several are picked in a row
        Palettes.show(Palettes.keyOf(Config.options?.bars?.theme ?? "", stillOf(path), Config.options?.colours?.accent ?? ""), null)
        Quickshell.execDetached(["nice", "-n", "10", "bash", "-c", 'exec "$1" --image "$2" --mode "$3" > "${XDG_RUNTIME_DIR:-/tmp}/umbra-colours.log" 2>&1', "_", Directories.wallpaperSwitchScriptPath, path, Appearance.dark ? "dark" : "light"])
    }
    function randomFromCurrentFolder(): void { pick.running = true }
    Process {
        id: pick
        command: ["sh", "-c", 'find -L "$1" -type f -regextype posix-extended -iregex ".*\\.(jpe?g|png|webp|avif|bmp|gif|mp4|webm|mkv)" | shuf -n 1', "sh", Directories.pictures + "/Wallpapers"]
        stdout: StdioCollector { onStreamFinished: root.apply(text.trim()) }
    }
}
