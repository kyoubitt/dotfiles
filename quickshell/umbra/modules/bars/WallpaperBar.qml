pragma ComponentBehavior: Bound

import QtQuick
import qs.modules.common

// The picker's toolbar: library or online, the search, the colours, and a small menu of filters. `picker` is WallpaperPicker.
Item {
    id: root
    required property var picker
    property alias field: field
    property bool menu: false
    readonly property var o: WallpaperState.options
    readonly property color ink: "#f3f1f4"
    readonly property color faint: "#1fffffff"
    readonly property bool narrow: width < 1000
    implicitHeight: pane.height
    signal key(event: var)

    component Chip: BarButton {
        id: chip
        property string label: ""
        property string icon: ""
        property bool on: false
        readonly property color dye: on ? BarStyle.inkOnAccent : root.ink
        tone: "plain"; toggled: on
        height: 36; width: icon !== "" && label === "" ? 40 : inside.width + 26
        Row {
            id: inside
            anchors.centerIn: parent; spacing: 7
            BarIcon { visible: chip.icon !== ""; anchors.verticalCenter: parent.verticalCenter; name: chip.icon; size: 20; color: chip.dye }
            BarText { visible: chip.label !== ""; anchors.verticalCenter: parent.verticalCenter; text: chip.label; font.pixelSize: BarStyle.px(14); font.weight: chip.on ? Font.DemiBold : Font.Medium; color: chip.dye }
        }
    }
    component Box: Rectangle { color: root.faint; radius: BarStyle.radiusSmall + 2; height: 40 }

    GlassPane {
        id: pane
        anchors.horizontalCenter: parent.horizontalCenter
        width: things.width + 18; height: things.height + 14
        radius: BarStyle.radiusMedium + 4
        color: Qt.alpha(root.picker.ground, root.o.glass === "dark" ? 0.94 : 0.5)
        MouseArea { anchors.fill: parent; onClicked: field.forceActiveFocus() }        // not "an empty spot"

        Flow {
            id: things
            anchors.centerIn: parent
            width: Math.min(root.width - 48, sides.width + search.width + dots.width + tools.width + (folder.visible ? folder.width + 8 : 0) + 24)
            spacing: 8
            Box {
                id: sides
                width: pair.width + 4
                Row {
                    id: pair
                    anchors.centerIn: parent; spacing: 2
                    Chip { label: "Library"; on: !root.picker.online; onTapped: root.picker.side(false) }
                    Chip { label: "Online"; on: root.picker.online; onTapped: root.picker.side(true) }
                }
            }
            Box {
                id: search
                width: root.narrow ? 170 : 230
                BarIcon { x: 11; anchors.verticalCenter: parent.verticalCenter; name: "search"; size: 18; color: "#b8ffffff" }
                TextInput {
                    id: field
                    anchors { left: parent.left; right: parent.right; leftMargin: 37; rightMargin: 10; verticalCenter: parent.verticalCenter }
                    clip: true; focus: true
                    color: root.ink; selectionColor: BarStyle.accent; selectedTextColor: BarStyle.inkOnAccent
                    font.family: Appearance.font.family.expressive; font.pixelSize: BarStyle.px(15)
                    maximumLength: 80
                    onTextChanged: root.picker.query = text
                    Keys.onPressed: event => root.key(event)
                }
                BarText { anchors { left: field.left; verticalCenter: parent.verticalCenter } visible: field.text === ""; text: "Type to search"; color: "#b8ffffff"; font.pixelSize: BarStyle.px(14) }
            }
            // "Show Nord wallpapers" in Settings: only that folder, until this is pressed
            Box { id: folder; visible: root.picker.folder !== ""; width: visible ? only.width + 4 : 0
                Chip { id: only; anchors.centerIn: parent; label: root.picker.folder; icon: "close"; onTapped: root.picker.folder = "" } }
            Row {
                id: dots
                height: 40
                Repeater {
                    model: root.picker.colorNames
                    delegate: Item {
                        id: dot
                        required property string modelData
                        readonly property int count: root.picker.counts[modelData] ?? 0
                        readonly property bool on: root.picker.colours.includes(modelData)
                        readonly property bool numbered: !root.picker.online && (root.o.numbers ?? true)
                        width: 40; height: 40
                        opacity: root.picker.online || count > 0 || on ? 1 : 0.35
                        Rectangle {
                            anchors.centerIn: parent; width: 36; height: 36; radius: 18
                            visible: dot.on; color: "transparent"; border { width: 2; color: "#ffffff" }
                        }
                        Rectangle {
                            anchors.centerIn: parent; width: 28; height: 28; radius: 14
                            color: root.picker.hues[dot.modelData]
                            scale: hov.hovered ? 1.1 : 1
                            Behavior on scale { NumberAnimation { duration: BarStyle.motionFast } }
                            BarText { visible: dot.numbered && dot.count > 0; anchors.centerIn: parent; text: dot.count; font.pixelSize: dot.count > 99 ? 11 : 12; font.weight: Font.Bold; color: "#141114"; style: Text.Normal }
                        }
                        HoverHandler { id: hov; cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: root.picker.pickColour(dot.modelData) }
                        BarTip { text: dot.modelData }
                    }
                }
            }
            Row {
                id: tools
                spacing: 8
                Box { width: filters.width + 4
                    Chip { id: filters; anchors.centerIn: parent; label: "Filters"; icon: "tune"; on: root.menu; onTapped: root.menu = !root.menu }
                    Rectangle { visible: root.picker.filtered && !root.menu; anchors { right: parent.right; top: parent.top; margins: 5 } width: 7; height: 7; radius: 3.5; color: BarStyle.accent } }
                Box { width: 44; Chip { id: gear; anchors.centerIn: parent; icon: "settings"; onTapped: root.picker.settings() } BarTip { text: "Wallpaper settings"; external: gear.hovered } }
            }
        }
    }

    GlassPane {
        id: sheet
        anchors { horizontalCenter: parent.horizontalCenter; top: pane.bottom; topMargin: 8 }
        width: rows.width + 32; height: rows.height + 28
        radius: BarStyle.radiusMedium + 4
        color: Qt.alpha(root.picker.ground, 0.92)
        opacity: root.menu ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: BarStyle.motionFast } }
        MouseArea { anchors.fill: parent }
        Column {
            id: rows
            anchors.centerIn: parent; spacing: 8
            Repeater {
                model: [{ k: "tone", l: "Brightness", o: [["", "All"], ["dark", "Dark"], ["light", "Light"]] },
                    root.picker.online ? null : { k: "only", l: "Show", o: [["", "All"], ["favourites", "Favourites"], ["videos", "Videos"], ["history", "Used before"]] },
                    { k: "least", l: "Smallest size", o: [[0, "Any"], [2560, "1440p"], [3840, "4K"]] },
                    root.picker.online ? { k: "netSort", l: "Sort", o: [["popular", "Popular"], ["newest", "Newest"], ["random", "Random"]] }
                        : { k: "sort", l: "Sort", o: [["colour", "Colour"], ["name", "Name"], ["newest", "Newest"], ["size", "Size"]] }].filter(r => r)
                delegate: Row {
                    id: line
                    required property var modelData
                    spacing: 3
                    BarText { width: BarStyle.px(120); anchors.verticalCenter: parent.verticalCenter; text: line.modelData.l; color: "#ccffffff"; font.pixelSize: BarStyle.px(14) }
                    Repeater {
                        model: line.modelData.o
                        delegate: Chip { required property var modelData; label: modelData[1]; on: root.picker[line.modelData.k] === modelData[0]; onTapped: root.picker.set(line.modelData.k, modelData[0]) }
                    }
                }
            }
        }
    }
}
