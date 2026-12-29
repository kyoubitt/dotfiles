pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Io
import Quickshell.Widgets
import qs.modules.bars
import qs.modules.common
import qs.services

// Settings > Extras > Time of day: a tile for each part of the day with its picture, when it begins, and buttons to pick a
// picture, a folder or the wallpaper in use.
Column {
    id: root
    spacing: 10
    readonly property var parts: [{ v: "morning", l: "Morning", i: "wb_twilight" }, { v: "day", l: "Day", i: "light_mode" }, { v: "evening", l: "Evening", i: "routine" }, { v: "night", l: "Night", i: "bedtime" }]
    function url(p: string): string { return "file://" + p.split("/").map(encodeURIComponent).join("/") }
    function put(slot: string, path: string): void { Config.options.bars.extras.day[slot] = path }

    Row {
        spacing: 10
        Repeater {
            model: root.parts
            delegate: Column {
                id: tile
                required property var modelData
                readonly property string path: DayWallpaper.want[modelData.v]
                readonly property bool folder: path !== "" && !(files.length === 1 && files[0] === path)
                readonly property bool now: DayWallpaper.on && DayWallpaper.slot === modelData.v
                property var files: []
                property bool read: false
                width: Math.floor((root.width - 30) / 4); spacing: 6
                onPathChanged: count()
                Component.onCompleted: count()
                function count(): void { files = []; read = false; counter.running = false; if (path !== "") { counter.command = DayWallpaper.finder(path); counter.running = true } }
                Process { id: counter; stdout: StdioCollector { onStreamFinished: { tile.files = DayWallpaper.pictures(text, tile.path); tile.read = true } } stderr: StdioCollector {} }

                ClippingRectangle {
                    width: parent.width; height: Math.round(width * 0.62); radius: BarStyle.radiusMedium; color: BarStyle.cardHigh
                    Image {
                        anchors.fill: parent; asynchronous: true; fillMode: Image.PreserveAspectCrop; sourceSize.width: 320
                        source: tile.files.length === 0 ? "" : WallpaperState.thumbUrl(tile.files[0]) || root.url(tile.files[0])
                    }
                    BarIcon { visible: tile.files.length === 0; anchors.centerIn: parent; name: tile.path !== "" && tile.read ? "broken_image" : tile.modelData.i; size: 30; color: BarStyle.faint }
                    Rectangle {
                        visible: tile.folder && tile.files.length > 0
                        x: 6; y: 6; height: 22; width: many.implicitWidth + 32; radius: 11; color: Qt.rgba(0, 0, 0, 0.6)
                        BarIcon { x: 7; anchors.verticalCenter: parent.verticalCenter; name: "folder"; size: 14; fill: 1; color: "#ffffff" }
                        BarText { id: many; x: 25; anchors.verticalCenter: parent.verticalCenter; text: tile.files.length; font.pixelSize: BarStyle.px(11); color: "#ffffff" }
                    }
                    Rectangle { visible: tile.now; anchors.fill: parent; radius: BarStyle.radiusMedium; color: "transparent"; border.width: 3; border.color: BarStyle.accent }
                }
                Column {
                    width: parent.width
                    BarText { text: tile.modelData.l; font.weight: Font.DemiBold; color: tile.now ? BarStyle.accent : BarStyle.text }
                    BarText { width: parent.width; elide: Text.ElideRight; font.pixelSize: BarStyle.px(12)
                        readonly property bool gone: tile.path !== "" && tile.read && tile.files.length === 0
                        text: gone ? "No picture there" : "From " + DayWallpaper.timeOf(tile.modelData.v); color: gone ? BarStyle.danger : BarStyle.subtext }
                }
                Row {
                    spacing: 2
                    component Pick: PanelButton { size: 30; iconSize: 17; radius: 15 }
                    Pick { icon: "image"; tip: "Pick a picture"; onTapped: root.choose(tile.modelData.v, false) }
                    Pick { icon: "folder"; tip: "Pick a folder: another picture each time"; onTapped: root.choose(tile.modelData.v, true) }
                    Pick { icon: "wallpaper"; tip: "Use the wallpaper of right now"; onTapped: root.put(tile.modelData.v, WallpaperState.current) }
                    Pick { visible: tile.path !== ""; tone: "plain"; icon: "close"; tip: "Leave the wallpaper alone then"; onTapped: root.put(tile.modelData.v, "") }
                }
            }
        }
    }
    BarText {
        width: root.width; wrapMode: Text.WordWrap; color: BarStyle.subtext; font.pixelSize: BarStyle.px(12)
        text: DayWallpaper.waiting ? "Changes as soon as you are done with the game, recording or lock screen."
            : (DayWallpaper.borders.known ? "Times follow the sun where you are." : "Fixed times, because there is no weather report.") + " A part without a picture leaves the wallpaper alone."
    }

    function choose(slot: string, folder: bool): void {
        if (dialog.running) return
        dialog.slot = slot
        dialog.command = ["zenity", "--file-selection", "--title=" + (folder ? "Pick a folder of wallpapers" : "Pick a wallpaper"), "--filename=" + WallpaperState.dir + "/"].concat(folder ? ["--directory"] : ["--file-filter=Pictures | *.png *.jpg *.jpeg *.webp *.PNG *.JPG *.JPEG *.WEBP"])
        dialog.running = true
    }
    Process {
        id: dialog
        property string slot
        stdout: StdioCollector { onStreamFinished: { const p = text.replace(/\n$/, ""); if (p.startsWith("/")) root.put(dialog.slot, p) } }
        stderr: StdioCollector {}
    }
}
