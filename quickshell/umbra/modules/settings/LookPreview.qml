import QtQuick
import QtQuick.Effects
import Quickshell.Widgets
import qs.modules.bars
import qs.services

// Settings > Look and Panels: a piece of the desktop in the glass as it is set right now. Click it to see how it moves.
Item {
    id: root
    height: 196
    property string head: ""
    property string title: ""
    property string blurb: ""
    ClippingRectangle {
        anchors.fill: parent; radius: BarStyle.radiusLarge; color: "#000000"
        Item {
            id: scene
            anchors.fill: parent
            Image { anchors.fill: parent; source: WallpaperState.thumbUrl(WallpaperState.current) || "file://" + WallpaperState.current; fillMode: Image.PreserveAspectCrop; asynchronous: true; sourceSize.width: 1200 }
        }
        Rectangle { width: parent.width * 0.62; height: parent.height; gradient: Gradient { orientation: Gradient.Horizontal; GradientStop { position: 0; color: Qt.rgba(0, 0, 0, 0.55) } GradientStop { position: 1; color: "transparent" } } }
        Column {
            x: 24; anchors { bottom: parent.bottom; bottomMargin: 20 } width: parent.width * 0.5
            BarText { text: root.head; color: Qt.rgba(1, 1, 1, 0.8); font.weight: Font.Medium }
            BarText { text: root.title; color: "#ffffff"; font.family: BarStyle.displayFont; font.pixelSize: BarStyle.px(28); font.weight: Font.Bold }
            BarText { visible: text !== ""; width: parent.width; wrapMode: Text.WordWrap; text: root.blurb; color: Qt.rgba(1, 1, 1, 0.85) }
        }
        // the bar's tabs and a popup, as they hang from the edge
        GlassSheet { width: 104; height: 30; cornerStart: true; radius: Math.min(BarStyle.radiusSheet, 15); color: BarStyle.glassClear
            Row { anchors.centerIn: parent; spacing: 5; Repeater { model: 4; Rectangle { required property int index; anchors.verticalCenter: parent.verticalCenter; width: index === 1 ? 20 : 7; height: 7; radius: 3.5; color: index === 1 ? BarStyle.accent : BarStyle.subtext } } } }
        GlassSheet { x: Math.round((parent.width - width) / 2); width: 118; height: 30; radius: Math.min(BarStyle.radiusSheet, 15); color: BarStyle.glassClear
            BarText { anchors.centerIn: parent; text: DateTime.time; font.weight: Font.DemiBold } }
        GlassSheet {
            id: drop
            property real p: 1
            x: parent.width - width; cornerEnd: true
            width: 84 + 146 * p; height: 30 + 104 * p; radius: Math.min(BarStyle.radiusSheet, height / 2); color: BarStyle.pouring(p)
            ShaderEffectSource { id: patch; visible: false; sourceItem: scene; sourceRect: Qt.rect(drop.x, 0, drop.width, drop.height); width: drop.width; height: drop.height }
            MultiEffect { z: -1; anchors.fill: parent; visible: BarStyle.blur; source: patch; blurEnabled: true; blur: 1; blurMax: 24; autoPaddingEnabled: false }
            NumberAnimation { id: fall; target: drop; property: "p"; from: 0; to: 1; duration: BarStyle.ms(BarStyle.liquid ? 460 : 280); easing.type: BarStyle.settle; easing.overshoot: BarStyle.give }
            Column {
                visible: drop.p > 0.6; opacity: Math.min(1, (drop.p - 0.6) / 0.3)
                x: 18; y: 32; spacing: 8; width: parent.width - 36
                BarText { text: "Speakers"; font.pixelSize: BarStyle.px(15); font.weight: Font.DemiBold }
                BarText { text: "Text on your glass"; color: BarStyle.subtext; font.pixelSize: BarStyle.px(12) }
                Rectangle { width: parent.width; height: 10; radius: 5; color: BarStyle.cardHigh; Rectangle { width: parent.width * 0.6; height: 10; radius: 5; color: BarStyle.accent } }
            }
        }
        Connections { target: BarStyle; function onMotionChanged() { root.play() } }
    }
    function play(): void { drop.p = 1; if (BarStyle.motion !== "off") fall.restart() }
    HoverHandler { cursorShape: Qt.PointingHandCursor }
    TapHandler { onTapped: root.play() }
}
