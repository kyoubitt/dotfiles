import QtQuick
import qs.modules.bars

// The one row every setting uses (the shape of ilyamiro's SettingsRow, serpantinum, AGPL-3.0): a title, a hint that wraps to
// two lines, and the control on the right, or under the text when `stacked`. A clickable row lights up under the pointer and
// taps like its control. A row found by the search flashes.
Item {
    id: row

    property string title: ""
    property string hint: ""
    property string icon: ""                // a Material Symbol for the chip on the left
    property string rowId: ""
    property bool stacked: false
    property bool clickable: false
    property bool divider: true
    property var registry: null              // where rows list themselves so the search can find them
    property string highlightId: ""
    default property alias control: slot.data
    property bool picked: false              // the keyboard is on it
    property bool changed: false             // not as it came: shows a way back
    readonly property bool usable: visible && title.length > 0
    signal tapped()
    signal undo()

    readonly property real pad: 16
    readonly property real lead: icon.length > 0 ? 38 : 0
    readonly property real headH: Math.max(textH, icon.length > 0 ? 24 : 0)
    readonly property real slotW: slot.childrenRect.width
    readonly property real slotH: slot.childrenRect.height
    readonly property real textW: (stacked ? width - 2 * pad : Math.max(120, width - 2 * pad - slotW - 16)) - lead
    readonly property real textH: (title.length > 0 ? titleText.height : 0) + (hintText.visible ? hintText.height + (title.length > 0 ? 2 : 0) : 0)

    width: parent ? parent.width : 400
    height: stacked ? Math.round(14 + headH + (headH > 0 ? 12 : 0) + slotH + 14) : Math.round(Math.max(56, headH + 22, slotH + 18))

    BarHoverFill { anchors { fill: parent; margins: 4 } hovered: row.clickable && hover.hovered; pressed: row.clickable && tap.pressed }
    Rectangle { visible: row.picked; anchors { fill: parent; margins: 3 } radius: BarStyle.radiusMedium; color: BarStyle.hoverFill; border.width: 2; border.color: BarStyle.focusRing }
    Rectangle {
        id: flash
        anchors { fill: parent; margins: 4 }
        radius: BarStyle.radiusSmall
        color: BarStyle.accent
        opacity: 0
    }
    SequentialAnimation {
        id: flashAnim
        NumberAnimation { target: flash; property: "opacity"; to: 0.28; duration: BarStyle.ms(280); easing.type: Easing.OutCubic }
        PauseAnimation { duration: 1100 }
        NumberAnimation { target: flash; property: "opacity"; to: 0; duration: 700; easing.type: Easing.InOutSine }
    }
    onHighlightIdChanged: if (rowId.length > 0 && highlightId === rowId) flashAnim.restart()

    BarIcon {
        visible: row.icon.length > 0
        x: row.pad; y: row.stacked ? 14 + Math.round((row.headH - height) / 2) : Math.round((row.height - height) / 2)
        name: row.icon; size: 22; color: BarStyle.subtext
    }
    Column {
        id: texts
        x: row.pad + row.lead
        y: row.stacked ? 14 + Math.round((row.headH - row.textH) / 2) : Math.round((row.height - row.textH) / 2)
        width: row.textW
        spacing: 2
        BarText { id: titleText; visible: row.title.length > 0; width: parent.width; elide: Text.ElideRight; text: row.title; font.pixelSize: BarStyle.px(14); font.weight: Font.Medium }
        BarText {
            id: hintText
            visible: text.length > 0
            width: parent.width; wrapMode: Text.WordWrap; maximumLineCount: 2; elide: Text.ElideRight
            font.pixelSize: BarStyle.px(13); color: BarStyle.subtext
            text: row.hint
        }
    }
    PanelButton {
        visible: row.changed && row.title.length > 0
        x: texts.x + Math.min(titleText.implicitWidth, row.textW - 26) + 4; y: texts.y + Math.round((titleText.height - height) / 2)
        tone: "plain"; size: 24; iconSize: 15; icon: "undo"; tip: "Put it back"
        onTapped: row.undo()
    }
    Item {
        id: slot
        x: row.stacked ? row.pad : row.width - row.pad - width
        y: row.stacked ? Math.round(14 + row.headH + (row.headH > 0 ? 12 : 0)) : Math.round((row.height - height) / 2)
        width: childrenRect.width; height: childrenRect.height
    }

    Rectangle {
        visible: row.divider
        anchors.bottom: parent.bottom
        x: row.pad; width: row.width - 2 * row.pad; height: 1
        color: BarStyle.border; opacity: 0.45
    }
    HoverHandler { id: hover; enabled: row.clickable; cursorShape: Qt.PointingHandCursor }
    TapHandler { id: tap; enabled: row.clickable; onTapped: row.tapped() }

    Component.onCompleted: if (registry && rowId.length > 0) registry[rowId] = row
    Component.onDestruction: if (registry && registry[rowId] === row) delete registry[rowId]
}
