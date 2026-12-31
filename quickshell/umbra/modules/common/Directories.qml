pragma Singleton

import QtCore
import QtQuick
import Quickshell

// Where things are, as plain paths.
Singleton {
    readonly property string home: Quickshell.env("HOME")
    function xdg(name: string, usual: string): string { return Quickshell.env(name) || home + usual }
    readonly property string genericCache: xdg("XDG_CACHE_HOME", "/.cache")
    readonly property string pictures: String(StandardPaths.writableLocation(StandardPaths.PicturesLocation)).replace("file://", "")
    // the shell's own: what it remembers, and what it can make again
    readonly property string state: xdg("XDG_STATE_HOME", "/.local/state") + "/quickshell"
    readonly property string cache: genericCache + "/quickshell"
    readonly property string shellConfig: xdg("XDG_CONFIG_HOME", "/.config") + "/umbra-shell"
    readonly property string shellConfigPath: shellConfig + "/config.json"
    readonly property string todoPath: state + "/user/todo.json"
    readonly property string notificationsPath: state + "/user/notifications.json"
    readonly property string shadesPath: state + "/user/generated/colors.json"
    // and the parts of its folder that are used from outside QML
    readonly property string assetsPath: Quickshell.shellPath("assets")
    readonly property string wallpaperSwitchScriptPath: Quickshell.shellPath("scripts/colors/switchwall.sh")

    // your picture: the one from the settings, else the one the login screen has, else the old ways
    readonly property string loginPicture: "/var/lib/AccountsService/icons/" + Quickshell.env("USER")
    readonly property string face: home + "/.face"
    readonly property string faceIcon: home + "/.face.icon"
    readonly property var avatars: [Config.options?.account?.avatar ?? "", loginPicture, face, faceIcon].filter(p => p !== "")

    Component.onCompleted: Quickshell.execDetached(["mkdir", "-p", shellConfig, state + "/user/generated", cache + "/media"])
}
