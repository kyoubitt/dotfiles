pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Widgets
import qs.modules.common

// Saved looks as cards with their wallpaper. A click switches to one; the three dots rename it, save the current look into
// it, or delete it. The last card saves what is on the screen now.
Grid {
    id: root
    readonly property real cell: Math.floor((width - (columns - 1) * spacing) / columns)
    columns: width > 620 ? 3 : 2; spacing: 12

    component Name: Rectangle {
        id: nm
        property alias text: field.text
        signal done(string text)
        signal gone()
        function begin(t: string): void { field.text = t; field.selectAll(); field.forceActiveFocus() }
        height: 38; radius: BarStyle.radiusSmall; color: BarStyle.cardHighSolid
        TextInput {
            id: field
            anchors { fill: parent; leftMargin: 12; rightMargin: 44 } verticalAlignment: TextInput.AlignVCenter; clip: true; maximumLength: 40
            color: BarStyle.text; selectionColor: BarStyle.accent; selectedTextColor: BarStyle.inkOnAccent
            font.family: BarStyle.displayFont; font.pixelSize: BarStyle.px(14); renderType: Text.NativeRendering
            onAccepted: nm.done(text)
            Keys.onEscapePressed: nm.gone()
        }
        PanelButton { anchors { right: parent.right; rightMargin: 4; verticalCenter: parent.verticalCenter } size: 30; iconSize: 18; icon: "check"; tip: "Save"; onTapped: nm.done(field.text) }
    }

    Repeater {
        model: Profiles.list
        delegate: ClippingRectangle {
            id: card
            required property var modelData
            readonly property bool on: Profiles.active === modelData.name
            property bool more: false
            property bool naming: false
            property bool sure: false
            width: root.cell; height: Math.round(width * 0.6); radius: BarStyle.radiusMedium; color: BarStyle.card
            onMoreChanged: { naming = false; sure = false }
            Image {
                anchors.fill: parent; asynchronous: true; fillMode: Image.PreserveAspectCrop; sourceSize.width: 520
                source: { const p = card.modelData.wallpaper; return !p ? "" : WallpaperState.thumbUrl(p) || "file://" + p }
                scale: hover.hovered && !card.more ? 1.04 : 1
                Behavior on scale { NumberAnimation { duration: BarStyle.motionNormal; easing.type: Easing.OutCubic } }
            }
            // so the name can be read on any picture
            Rectangle { anchors.fill: parent; gradient: Gradient { GradientStop { position: 0.45; color: "transparent" } GradientStop { position: 1; color: Qt.rgba(0, 0, 0, 0.78) } } }
            HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
            TapHandler { enabled: !card.more; onTapped: if (!card.on) Profiles.apply(card.modelData.name) }
            Row {
                x: 14; anchors { bottom: parent.bottom; bottomMargin: 12 } spacing: 8; visible: !card.more
                Rectangle { visible: card.on; width: 22; height: 22; radius: 11; color: BarStyle.accent; BarIcon { anchors.centerIn: parent; name: "check"; size: 16; color: BarStyle.inkOnAccent } }
                BarText { anchors.verticalCenter: parent.verticalCenter; width: Math.min(implicitWidth, card.width - 28 - (card.on ? 30 : 0) - (dots.visible ? 62 : 0)); elide: Text.ElideRight; textFormat: Text.PlainText; text: card.modelData.name; font.pixelSize: BarStyle.px(16); font.weight: Font.Bold; color: "#ffffff" }
            }
            // its colours
            Row {
                id: dots
                visible: !card.more && (card.modelData.colours?.length ?? 0) > 0
                anchors { right: parent.right; rightMargin: 14; bottom: parent.bottom; bottomMargin: 15 } spacing: -5
                Repeater { model: card.modelData.colours ?? []; delegate: Rectangle { required property var modelData; width: 16; height: 16; radius: 8; color: modelData } }
            }
            Rectangle { anchors.fill: parent; visible: opacity > 0; opacity: card.more ? 1 : 0; color: Qt.alpha(BarStyle.surface, 0.94); Behavior on opacity { NumberAnimation { duration: BarStyle.motionFast } } }
            Column {
                visible: card.more && !card.naming; anchors { left: parent.left; right: parent.right; margins: 10; verticalCenter: parent.verticalCenter } spacing: 2
                Repeater {
                    model: [{ icon: "edit", t: "Rename" }, { icon: "save", t: "Save current look here" }, { icon: "delete", t: card.sure ? "Really delete?" : "Delete" }]
                    delegate: BarButton {
                        id: act
                        required property var modelData
                        required property int index
                        tone: "plain"; width: (parent?.width ?? 0) - (index === 0 ? 40 : 0); height: 38; radius: BarStyle.radiusSmall
                        onTapped: {
                            if (index === 0) { card.naming = true; name.begin(card.modelData.name) }
                            else if (index === 1) { card.more = false; Profiles.capture(card.modelData.name) }
                            else if (card.sure) Profiles.remove(card.modelData.name); else card.sure = true
                        }
                        readonly property color tint: index === 2 ? BarStyle.danger : BarStyle.text
                        BarIcon { x: 10; anchors.verticalCenter: parent.verticalCenter; name: act.modelData.icon; size: 19; color: act.tint }
                        BarText { x: 40; anchors.verticalCenter: parent.verticalCenter; width: parent.width - x - 6; elide: Text.ElideRight; text: act.modelData.t; font.pixelSize: BarStyle.px(14); color: act.tint }
                    }
                }
            }
            Name { id: name; visible: card.naming; anchors { left: parent.left; right: parent.right; margins: 12; verticalCenter: parent.verticalCenter } onDone: t => { card.more = false; Profiles.rename(card.modelData.name, t) } onGone: card.more = false }
            PanelButton {
                visible: hover.hovered || card.more || BarState.touch; anchors { right: parent.right; top: parent.top; margins: 8 } size: 32; iconSize: 19
                icon: card.more ? "close" : "more_horiz"; tip: card.more ? "Close" : "Rename, save or delete"; onTapped: card.more = !card.more
            }
        }
    }
    Rectangle {
        id: fresh
        property bool naming: false
        width: root.cell; height: Math.round(width * 0.6); radius: BarStyle.radiusMedium; color: fh.hovered && !naming ? BarStyle.cardHigh : BarStyle.card
        Behavior on color { ColorAnimation { duration: BarStyle.motionFast } }
        HoverHandler { id: fh; cursorShape: Qt.PointingHandCursor }
        TapHandler { enabled: !fresh.naming; onTapped: { fresh.naming = true; first.begin(Profiles.suggest()) } }
        Column {
            anchors.centerIn: parent; spacing: 8; visible: !fresh.naming
            BarIcon { anchors.horizontalCenter: parent.horizontalCenter; name: "add"; size: 30; color: BarStyle.accent }
            BarText { anchors.horizontalCenter: parent.horizontalCenter; text: "Save current look"; font.pixelSize: BarStyle.px(15); font.weight: Font.DemiBold }
        }
        Column {
            visible: fresh.naming; anchors { left: parent.left; right: parent.right; margins: 12; verticalCenter: parent.verticalCenter } spacing: 8
            BarText { text: "Name"; font.pixelSize: BarStyle.px(14); color: BarStyle.subtext }
            Name { id: first; width: parent.width; onDone: t => { if (t.trim() !== "") Profiles.capture(t); fresh.naming = false } onGone: fresh.naming = false }
        }
    }
}
