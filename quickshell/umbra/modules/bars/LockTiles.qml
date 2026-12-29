import QtQuick
import Quickshell.Widgets
import qs.services
import qs.modules.common
import qs.modules.lockScreen

// Settings > Lock screen: the ways the desktop can give way, as small pictures that play under the pointer and when
// ticked. Several can be on; the lock takes one of them by chance. `readers` shows the fingerprint readers instead.
Flow {
    id: root
    property var opts: []
    property var value
    property bool readers: false
    signal picked(var v)
    spacing: 10
    readonly property int per: readers ? 3 : 4
    readonly property var chosen: readers ? [value] : [...(value ?? [])]
    function press(v: string): void {
        if (readers) picked(v)
        else picked(opts.map(o => o.v).filter(o => (o === v) !== chosen.includes(o)))
    }

    Repeater {
        model: root.opts
        delegate: Item {
            id: tile
            required property var modelData
            readonly property bool on: root.chosen.includes(modelData.v)
            width: Math.floor((root.width - (root.per - 1) * root.spacing) / root.per); height: Math.round(width * 0.6) + 28
            onOnChanged: if (on) play()
            function play(): void { if (fx.item) fx.item.start() }
            HoverHandler { id: hov; cursorShape: Qt.PointingHandCursor; onHoveredChanged: if (hovered) tile.play() }
            TapHandler { onTapped: root.press(tile.modelData.v) }

            ClippingRectangle {
                id: frame
                width: parent.width; height: parent.height - 28; radius: BarStyle.radiusMedium; color: BarStyle.card
                // under it: the lock screen, small
                Image { id: wall; anchors.fill: parent; source: Wallpapers.effectiveWallpaperUrl; sourceSize: Qt.size(480, 300); fillMode: Image.PreserveAspectCrop; asynchronous: true }
                Rectangle { anchors.fill: parent; color: "black"; opacity: root.readers ? 0.45 : 0.3 }
                BarText { visible: !root.readers; anchors.centerIn: parent; text: DateTime.time; color: "#ffffff"; font.family: BarStyle.displayFont; font.pixelSize: Math.round(frame.height * 0.3); font.weight: Font.DemiBold }
                Loader {
                    id: fx
                    anchors.fill: parent; active: !root.readers && wall.status === Image.Ready
                    sourceComponent: LockIntro {
                        kind: tile.modelData.v; picture: desk; reveal: 0.46
                        onFinished: rest.restart()
                        // back to the middle of it, so the picture still says what it is
                        NumberAnimation on reveal { id: rest; running: false; from: 0; to: 0.46; duration: BarStyle.ms(500); easing.type: Easing.OutCubic }
                        ShaderEffectSource { id: desk; width: frame.width; height: frame.height; sourceItem: wall; visible: false }
                    }
                }
                Loader {
                    anchors.centerIn: parent; active: root.readers
                    sourceComponent: FingerReader { width: Math.round(frame.height * 0.86); look: tile.modelData.v; ink: "#ffffff"; moving: hov.hovered || tile.on }
                }
                Rectangle { anchors.fill: parent; radius: frame.radius; color: "transparent"; border.width: tile.on ? 2 : 0; border.color: BarStyle.accent }
                Rectangle {
                    visible: tile.on; anchors { right: parent.right; top: parent.top; margins: 8 } width: 22; height: 22; radius: 11; color: BarStyle.accent
                    BarIcon { anchors.centerIn: parent; name: "check"; size: 16; color: BarStyle.inkOnAccent }
                }
            }
            BarText { anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom } text: tile.modelData.l; color: tile.on ? BarStyle.text : BarStyle.subtext; font.weight: tile.on ? Font.DemiBold : Font.Normal }
        }
    }
}
