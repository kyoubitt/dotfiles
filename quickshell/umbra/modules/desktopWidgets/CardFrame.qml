import QtQuick
import qs.modules.bars

// What every desktop card stands on: a pane of Umbra's glass with room round its content. `bare` leaves the pane out, for a
// card on a panel's own glass or straight on the wallpaper; its words then stand on whatever is there.
Item {
    id: root
    property bool bare: false
    property real pad: 16
    property ShaderEffectSource wall: null         // the wallpaper out of focus, and where on it the card lies
    property point at
    default property alias content: inside.data

    GlassPane { anchors.fill: parent; visible: !root.bare; radius: BarStyle.radiusPane; color: BarStyle.glass; backdrop: root.wall; origin: root.at; bend: 0 }
    Item { id: inside; anchors.fill: parent; anchors.margins: root.bare ? 4 : root.pad }
}
