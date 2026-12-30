pragma ComponentBehavior: Bound

import QtQuick
import Umbra.Windows
import qs.services
import qs.modules.common.widgets

// The cards of Alt+Tab's circle, drawn by the plugin (quickshell/plugin/flipview.cpp). A file of its own: without the plugin
// only this one fails to load, and FlipCardsPlain takes over.
Item {
    id: root
    property var owner: null                    // the switcher: entries, turn, revealed, iconFor()
    property alias tall: cards.tall
    readonly property alias drop: cards.drop
    signal chosen(index: int)                   // -1: beside them
    signal closed(index: int)
    signal rolled(by: int)

    function shape(w: var): real { const s = w?.layout?.window_size ?? [16, 9]; return s[0] / Math.max(1, s[1]) }
    readonly property var list: (owner?.entries ?? []).map(w => ({ id: w.id, aspect: root.shape(w), icon: owner.iconFor(w), still: WindowPreviewService.direct ? "" : WindowPreviewService.getPreviewUrl(w.id) ?? "" }))
    readonly property alias cards: cards

    FlipView {
        id: cards
        anchors.fill: parent
        cards: root.list; turn: root.owner?.turn ?? 0; shown: root.owner?.revealed ?? false
        duration: BarStyle.ms(240); radius: BarStyle.radiusPane; base: BarStyle.surface
    }
    // the plugin gets each app's icon as a picture, once
    Repeater {
        model: [...new Set(root.list.map(c => c.icon))].filter(n => !cards.hasIcon(n))
        delegate: SmartAppIcon {
            id: sign
            required property string modelData
            x: -400; icon: modelData; iconSize: 128
            Timer { running: true; interval: 40; repeat: true; property int n: 0; onTriggered: { sign.grabToImage(r => cards.giveIcon(sign.modelData, r.image)); if (++n > 4) stop(); interval *= 2.5 } }
        }
    }
    MouseArea {
        anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.LeftButton | Qt.MiddleButton
        cursorShape: cards.hovered >= 0 ? Qt.PointingHandCursor : Qt.ArrowCursor
        onPositionChanged: m => cards.hovered = cards.cardAt(m.x, m.y)
        onExited: cards.hovered = -1
        onClicked: m => { const i = cards.cardAt(m.x, m.y); if (m.button === Qt.LeftButton) root.chosen(i); else if (i >= 0) root.closed(i) }
        onWheel: w => root.rolled(w.angleDelta.y > 0 ? -1 : 1)
    }
}
