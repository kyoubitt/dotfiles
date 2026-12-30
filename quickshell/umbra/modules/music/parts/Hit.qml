import QtQuick
import qs.modules.music

// A button that owns its click. TapHandler only watches a press, so a TapHandler button sitting on a clickable row or card
// lets the row react too (add to playlist also played the song). A MouseArea accepts the press, so nothing underneath sees it.
Item {
    id: hit
    property bool pointer: true
    property string tip: ""            // shown in a small label after a moment of hovering (what an icon does)
    onHoveredChanged: if (tip) { if (hovered) MusicStore.showTip(hit, tip); else MusicStore.hideTip(hit) }
    Component.onDestruction: if (tip) MusicStore.hideTip(hit)
    readonly property bool hovered: ma.containsMouse
    readonly property bool pressed: ma.pressed
    signal tapped()
    MouseArea {
        id: ma
        anchors.fill: parent
        hoverEnabled: true
        enabled: hit.enabled && hit.visible
        cursorShape: hit.pointer ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: { if (hit.tip) MusicStore.hideTip(hit); hit.tapped() }
    }
}
