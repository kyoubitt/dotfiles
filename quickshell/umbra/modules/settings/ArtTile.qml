import QtQuick
import Quickshell.Widgets
import qs.modules.bars
import qs.modules.common
import qs.services

// A choice shown instead of named: your own screen, small, with the option on it. The bar's height, the icons' size and the
// wallpaper follow the real settings.
Item {
    id: tile

    property string art: ""              // barlook | dockstyle | spectrum | scheme | pill | banner | edges
    property string val: ""
    property string label: ""
    property bool selected: false
    signal tapped()

    readonly property real barH: Math.round(Config.getNestedValue("bars.top.height", 34) * 0.36)
    readonly property real iconPx: Math.round(Config.getNestedValue("iris.dock.iconSize", 40) * 0.26)
    readonly property color plate: BarStyle.surface
    readonly property color ink: BarStyle.text

    width: 176; height: 138

    component Line: Rectangle { height: 3; radius: 1.5; color: tile.ink }
    component Dot: Rectangle { width: 5; height: 5; radius: 2.5; color: tile.ink }
    component Look: Rectangle {
        property bool light: false
        property bool ink: false
        color: light ? "#f5f2f7" : ink ? "#000000" : "#1c1c1f"
        Rectangle { x: 14; y: 16; width: 74; height: 67; radius: 8; color: parent.light ? "#ffffff" : parent.ink ? "#151517" : "#2b2b30" }
        Line { x: 24; y: 28; width: 40; height: 5; radius: 2.5; color: parent.light ? "#26262b" : "#f0f0f3" }
        Line { x: 24; y: 40; width: 52; opacity: 0.6; color: parent.light ? "#26262b" : "#f0f0f3" }
        Line { x: 24; y: 48; width: 34; opacity: 0.6; color: parent.light ? "#26262b" : "#f0f0f3" }
        Rectangle { x: 24; y: 60; width: 30; height: 12; radius: 6; color: BarStyle.accent }
    }

    ClippingRectangle {
        id: face
        width: parent.width; height: 99; radius: BarStyle.radiusMedium; color: BarStyle.cardHigh
        Image {
            visible: tile.art !== "scheme"; anchors.fill: parent; asynchronous: true; fillMode: Image.PreserveAspectCrop; sourceSize.width: 352
            source: { const p = Config.options?.background?.wallpaperPath ?? ""; return p === "" || p.startsWith("file://") ? p : "file://" + p }
            scale: hover.hovered ? 1.04 : 1
            Behavior on scale { NumberAnimation { duration: BarStyle.motionNormal; easing.type: Easing.OutCubic } }
        }

        // light, dark, black, or both halves
        Look { visible: tile.art === "scheme"; anchors.fill: parent; light: tile.val === "light"; ink: tile.val === "ink" }
        Item { visible: tile.art === "scheme" && tile.val === "auto"; x: parent.width / 2; width: parent.width / 2; height: parent.height; clip: true; Look { x: -parent.width; width: face.width; height: face.height; light: true } }

        // the bar: three tabs, or one strip
        Item {
            visible: tile.art === "barlook"; width: parent.width; height: tile.barH
            Rectangle { visible: tile.val === "strip"; anchors.fill: parent; color: tile.plate }
            Rectangle { visible: tile.val === "tabs"; width: 50; height: parent.height; bottomRightRadius: 6; color: tile.plate }
            Rectangle { visible: tile.val === "tabs"; anchors.horizontalCenter: parent.horizontalCenter; width: 46; height: parent.height; bottomLeftRadius: 6; bottomRightRadius: 6; color: tile.plate }
            Rectangle { visible: tile.val === "tabs"; anchors.right: parent.right; width: 42; height: parent.height; bottomLeftRadius: 6; color: tile.plate }
            Row { x: 6; anchors.verticalCenter: parent.verticalCenter; spacing: 4; Dot { anchors.verticalCenter: parent.verticalCenter } Dot { anchors.verticalCenter: parent.verticalCenter } Line { anchors.verticalCenter: parent.verticalCenter; width: 20 } }
            Text { anchors.centerIn: parent; text: DateTime.time.replace(/\s*[ap]m$/i, ""); font.family: BarStyle.displayFont; font.pixelSize: Math.max(7, tile.barH - 4); font.weight: Font.Bold; color: tile.ink }
            Row { anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter } spacing: 4; Dot {} Dot {} Dot { color: BarStyle.accent } }
        }

        // the dock
        Rectangle {
            visible: tile.art === "dockstyle" || tile.art === "spectrum"
            readonly property bool classic: tile.art === "dockstyle" && tile.val === "classic"
            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: classic ? 6 : 0 }
            width: icons.width + 16; height: tile.iconPx + 10; color: tile.plate
            radius: classic ? height / 2 : 0; topLeftRadius: classic ? height / 2 : 8; topRightRadius: topLeftRadius
            Row { id: icons; anchors.centerIn: parent; spacing: 5; Repeater { model: 5; Rectangle { required property int index; width: tile.iconPx; height: width; radius: parent.parent.classic ? width / 2 : 3; color: index === 1 ? BarStyle.accent : Qt.alpha(tile.ink, 0.75) } } }
            Row {
                visible: tile.art === "spectrum"; spacing: 3
                anchors { horizontalCenter: parent.horizontalCenter; bottom: tile.val === "wave" ? parent.top : parent.bottom }
                Repeater { model: 12; Rectangle { required property int index; anchors.bottom: parent?.bottom; width: 4; height: 4 + Math.abs(Math.sin(index * 1.3)) * (tile.val === "wave" ? 16 : 11); radius: 2; color: BarStyle.accent; opacity: 0.85 } }
            }
        }

        // the volume's pill
        Rectangle {
            visible: tile.art === "pill"
            readonly property bool side: tile.val === "side"
            width: side ? 12 : 58; height: side ? 48 : 12; radius: 6; color: tile.plate
            x: side ? parent.width - width - 6 : Math.round((parent.width - width) / 2); y: tile.val === "top" ? 6 : side ? Math.round((parent.height - height) / 2) : parent.height - height - 6
            Rectangle { x: 3; y: parent.side ? 18 : 3; width: parent.side ? 6 : 34; height: parent.side ? 27 : 6; radius: 3; color: BarStyle.accent }
        }

        // a message
        Rectangle {
            visible: tile.art === "banner"; width: Math.round(Config.getNestedValue("bars.notifications.width", 380) * 0.2); height: 20; radius: 6; color: tile.plate
            x: Math.round((parent.width - width) / 2); y: tile.val === "top" ? 6 : parent.height - height - 6
            Dot { x: 7; y: 7 } Line { x: 18; y: 6; width: 30 } Line { x: 18; y: 12; width: 44; opacity: 0.6 }
        }

        // panels at the sides
        Repeater {
            model: tile.art !== "edges" ? [] : tile.val === "both" ? [0, 1] : tile.val === "left" ? [0] : [1]
            Rectangle {
                required property int modelData
                x: modelData ? parent.width - width : 0; y: 14; width: 40; height: parent.height - 28; color: tile.plate
                topLeftRadius: modelData ? 8 : 0; bottomLeftRadius: topLeftRadius; topRightRadius: modelData ? 0 : 8; bottomRightRadius: topRightRadius
                Column { x: 7; y: 10; spacing: 6; Line { width: 26; color: BarStyle.accent } Line { width: 20 } Line { width: 24 } Line { width: 16 } }
            }
        }
    }
    // the chosen one is filled and ticked
    Rectangle {
        scale: 1 / tile.scale                // the picture shrinks on a narrow page, its name stays readable
        anchors.horizontalCenter: face.horizontalCenter; y: 107; width: words.width + 24; height: 30; radius: 15
        color: tile.selected ? BarStyle.accent : hover.hovered ? BarStyle.cardHigh : "transparent"
        Behavior on color { ColorAnimation { duration: BarStyle.motionFast } }
        Row {
            id: words
            anchors.centerIn: parent; spacing: 5
            BarIcon { visible: tile.selected; anchors.verticalCenter: parent.verticalCenter; name: "check"; size: 17; color: BarStyle.inkOnAccent }
            BarText { anchors.verticalCenter: parent.verticalCenter; text: tile.label; font.pixelSize: BarStyle.px(14); font.weight: tile.selected ? Font.Bold : Font.Medium; color: tile.selected ? BarStyle.inkOnAccent : BarStyle.text }
        }
    }
    HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
    TapHandler { onTapped: tile.tapped() }
}
