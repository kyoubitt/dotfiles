import QtQuick
import Quickshell
import Quickshell.Widgets

// A strip of wallpapers: the ones you used last, then the rest. One tap changes the picture and every colour with it.
Item {
    id: root
    property bool watching: false
    implicitHeight: 84
    onWatchingChanged: if (watching && WallpaperState.items.length === 0) WallpaperState.refresh()
    // made once per opening, so the strip does not reorder itself under the finger that picks from it
    property var paths: []
    readonly property int known: WallpaperState.items.length
    onKnownChanged: fill()
    Component.onCompleted: { fill(); if (watching && known === 0) WallpaperState.refresh() }
    onVisibleChanged: if (visible) fill()
    function fill(): void {
        const all = WallpaperState.items.map(i => i.path), last = [WallpaperState.current, ...WallpaperState.favourites, ...WallpaperState.history].filter((p, i, a) => a.indexOf(p) === i && all.includes(p))
        paths = last.concat(all.filter(p => !last.includes(p))).slice(0, 40)
    }
    ListView {
        id: strip
        anchors.fill: parent; orientation: ListView.Horizontal; spacing: 8; clip: true
        model: root.paths; cacheBuffer: 200; boundsBehavior: Flickable.StopAtBounds
        header: Item {
            width: 60; height: 76
            BarButton { id: all; width: 52; height: 76; radius: BarStyle.radiusSmall; tone: "tonal"; onTapped: { BarState.closeAll(); Quickshell.execDetached(["qs", "ipc", "--pid", String(Quickshell.processId), "call", "wallpaper", "open"]) }
                BarIcon { anchors.centerIn: parent; name: "apps"; size: 22; color: all.ink } }
        }
        delegate: ClippingRectangle {
            id: cell
            required property string modelData
            readonly property bool on: WallpaperState.current === modelData
            width: 122; height: 76; radius: BarStyle.radiusSmall; color: BarStyle.cardHigh
            Image { anchors.fill: parent; source: WallpaperState.thumbUrl(cell.modelData); asynchronous: true; fillMode: Image.PreserveAspectCrop; sourceSize.width: 244 }
            Rectangle { anchors.fill: parent; radius: BarStyle.radiusSmall; color: "transparent"; border.width: cell.on ? 3 : hv.hovered ? 2 : 0; border.color: BarStyle.accent }
            HoverHandler { id: hv; cursorShape: Qt.PointingHandCursor }
            TapHandler { onTapped: WallpaperState.apply(cell.modelData, "", 0.5, 0.5) }
        }
        WheelHandler { acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad; onWheel: w => { const d = Math.abs(w.angleDelta.x) > Math.abs(w.angleDelta.y) ? w.angleDelta.x : w.angleDelta.y; strip.contentX = Math.max(strip.originX, Math.min(strip.originX + strip.contentWidth - strip.width, strip.contentX - d)); w.accepted = true } }
    }
}
