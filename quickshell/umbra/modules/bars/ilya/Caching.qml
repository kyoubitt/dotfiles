pragma Singleton
import QtQuick
import Quickshell

QtObject {
    readonly property string umbraDir: Qt.resolvedUrl(".").toString().replace("file://", "").replace(/\/$/, "")
    readonly property string home: Quickshell.env("HOME") ?? ""
    readonly property string stateDir: home + "/.local/state/umbra"
    readonly property string qsDir: umbraDir
    readonly property string runDir: (Quickshell.env("XDG_RUNTIME_DIR") ?? "/tmp") + "/umbra"
    readonly property string cacheDir: (Quickshell.env("XDG_CACHE_HOME") ?? ((Quickshell.env("HOME") ?? "") + "/.cache")) + "/umbra-bar"
    function getCacheDir(name) {
        return cacheDir + "/" + name;
    }
}
