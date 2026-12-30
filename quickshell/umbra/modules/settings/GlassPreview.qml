import QtQuick
import QtQuick.Effects
import Quickshell.Widgets
import qs.services
import qs.modules.bars

// Settings > Look > Glass: the wallpaper with an open panel and a button of the power menu, made of the real glass, so every
// slider below shows here what it does. What the last slider changed steps forward.
ClippingRectangle {
    id: root
    height: Math.round(width * 0.42); radius: BarStyle.radiusMedium; color: "#000000"
    property string about: ""
    readonly property real rim: BarStyle.rim
    readonly property real bend: BarStyle.bend
    readonly property real tint: BarStyle.glassTint
    onRimChanged: note("light")
    onBendChanged: note("bend")
    onTintChanged: note("light")
    function note(what: string): void { about = what; calm.restart() }
    Timer { id: calm; interval: 1600; onTriggered: root.about = "" }

    Image { id: pic; anchors.fill: parent; source: "file://" + WallpaperState.current; fillMode: Image.PreserveAspectCrop; asynchronous: true; sourceSize.width: 900 }
    ShaderEffectSource { id: behind; visible: false; anchors.fill: parent; sourceItem: pic; textureSize: Qt.size(root.width * 1.5, root.height * 1.5) }

    // a panel, open from the bar
    Item {
        id: pane
        x: 28; width: Math.round(parent.width * 0.5); height: Math.round(parent.height * 0.78)
        ShaderEffectSource { id: piece; visible: false; sourceItem: pic; sourceRect: Qt.rect(pane.x - 12, 0, pane.width + 24, pane.height); width: pane.width + 24; height: pane.height }
        // blurred only where the glass is
        Item {
            id: mask; anchors { fill: parent; leftMargin: -12; rightMargin: -12 } visible: false; layer.enabled: true
            GlassSheet { x: 12; width: pane.width; height: pane.height; flare: 12; color: "#ffffff" }
        }
        MultiEffect { anchors { fill: parent; leftMargin: -12; rightMargin: -12 } visible: BarStyle.blur || !BarStyle.clear && !BarStyle.solid; source: piece; blurEnabled: BarStyle.blur; blur: 1; blurMax: 40; autoPaddingEnabled: false; maskEnabled: true; maskSource: mask }
        GlassSheet { anchors.fill: parent; flare: 12; color: BarStyle.glass }
        Column {
            x: 22; y: 18; width: parent.width - 44; spacing: 5
            BarText { text: DateTime.time; font.pixelSize: BarStyle.px(34); font.weight: Font.Bold }
            BarText { text: DateTime.date; color: BarStyle.subtext }
        }
        Rectangle {
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 18 } height: 40; radius: BarStyle.radiusMedium; color: BarStyle.card
            Row { x: 12; spacing: 10; anchors.verticalCenter: parent.verticalCenter
                BarIcon { name: "volume_up"; size: 20; color: BarStyle.accent; anchors.verticalCenter: parent.verticalCenter }
                Rectangle { width: pane.width - 106; height: 6; radius: 3; color: BarStyle.cardHigh; anchors.verticalCenter: parent.verticalCenter; Rectangle { width: parent.width * 0.6; height: 6; radius: 3; color: BarStyle.accent } }
            }
        }
        scale: root.about === "light" ? 1.03 : 1; transformOrigin: Item.Top
        Behavior on scale { NumberAnimation { duration: BarStyle.ms(180); easing.type: Easing.OutCubic } }
    }
    // a button of the power menu
    GlassPane {
        id: lens
        readonly property real d: Math.round(root.height * 0.52 * grow)
        property real grow: root.about === "bend" ? 1.22 : 1
        Behavior on grow { NumberAnimation { duration: BarStyle.ms(180); easing.type: Easing.OutCubic } }
        width: d; height: d; radius: d / 2
        x: Math.round(pane.x + pane.width + (root.width - pane.x - pane.width - d) / 2); y: Math.round(root.height * 0.62 - d / 2)       // low, where a picture has most to bend
        backdrop: behind; bevel: d * 0.36; bend: d * 0.48; frost: 1; color: Qt.alpha(BarStyle.surface, 0.3)
        BarIcon { anchors.centerIn: parent; name: "power_settings_new"; size: Math.round(lens.d * 0.32); fill: 1; color: "#ffffff" }
    }
}
