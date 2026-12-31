import QtQuick
import Quickshell
import Quickshell.Io

Window {
    id: win
    title: "Umbra installer"
    width: 1280; height: 768; minimumWidth: 640; minimumHeight: 400; visible: true; color: Look.dim
    visibility: Quickshell.env("UMBRA_KIOSK") ? Window.FullScreen : Window.Windowed
    onClosing: e => { if (App.running && !App.finished) { e.accepted = false; if (App.page !== "review") App.sheet = "close" } else App.quit() }
    // setup.sh waits for this: without it the terminal installer takes over
    FileView { id: ready; path: Quickshell.env("UMBRA_READY") ?? ""; preload: false; printErrors: false }
    property bool told: false
    onFrameSwapped: if (!told) { told = true; if (Quickshell.env("UMBRA_READY")) ready.setText("ready\n") }
    Component.onCompleted: Quickshell.watchFiles = false      // the update of the files must not restart it
    Shortcut { sequence: "F11"; onActivated: win.visibility = win.visibility === Window.FullScreen ? Window.Windowed : Window.FullScreen }
    Shortcut { sequence: "Escape"; onActivated: { if (["details", "packages", "close"].includes(App.sheet)) App.sheet = ""; else if (App.sheet === "password") App.cancelPassword() } }

    // drawn for 1280 by 720 and made as large as the window allows; what is left over goes to the wallpaper
    Item {
        id: stage
        readonly property real s: Math.min(win.width / 1280, win.height / 720)
        width: win.width / s; height: win.height / s; scale: s; transformOrigin: Item.TopLeft
        Image { id: now; anchors.fill: parent; fillMode: Image.PreserveAspectCrop; source: Look.walls[Look.wall]?.picture ?? "" }
        // the one before fades out over it
        Image { id: before; property url last; anchors.fill: parent; fillMode: Image.PreserveAspectCrop; opacity: 0; NumberAnimation on opacity { id: fade; running: false; from: 1; to: 0; duration: Look.ms } }
        Connections { target: Look; function onWallChanged() { before.source = before.last; before.last = now.source; if (!Look.still) fade.restart() } }
        Component.onCompleted: before.last = now.source
        Rectangle { anchors.fill: parent; color: Look.dim; Behavior on opacity { NumberAnimation { duration: Look.ms } }
            opacity: App.page === "ending" ? (ending.wrote ? 0 : 0.7) : ({ settings: 0.3, wallpaper: 0.5, eclipse: 0.7, welcome: 0.78 })[App.page] ?? 0.82 }
        Item {
            id: frame; width: 1280; height: 720; x: (stage.width - 1280) / 2; y: (stage.height - 720) / 2
            Welcome {} Check {} Choose {} Review {} Eclipse {} Wallpaper {} Restore {}
        }
        Settings { stage: stage; x: frame.x; y: frame.y }
        Ending { id: ending; stage: stage }
        Item { id: above; width: 1280; height: 720; x: frame.x; y: frame.y; z: 5 }
        Sheets { stage: stage; frame: above; anchors.fill: parent; z: 4 }
    }
    HoverHandler { onPointChanged: if (Look.keys && Math.abs(point.velocity.x) + Math.abs(point.velocity.y) > 0) Look.keys = false }
}
