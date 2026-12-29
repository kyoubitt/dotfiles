import QtQuick

// The square icon button of the side panels' headers: pin, close, settings, lock, session. Ripple and state layers from
// BarButton, a tooltip, and the icon lit in the accent while `toggled`.
BarButton {
    id: root

    property string icon: ""
    property string tip: ""
    property int size: 36
    property int iconSize: 18
    property bool solid: toggled

    tone: "tonal"
    width: size; height: size
    radius: BarStyle.radiusSmall

    BarIcon { anchors.centerIn: parent; name: root.icon; size: root.iconSize; fill: root.solid ? 1 : 0; color: root.ink }
    BarTip { text: root.tip; external: root.hovered }
}
