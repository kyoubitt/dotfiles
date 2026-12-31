import QtQuick
import qs.modules.bars

// An icon and the card's name.
Row {
    property alias icon: i.name
    property alias text: t.text
    spacing: 6
    BarIcon { id: i; anchors.verticalCenter: parent.verticalCenter; size: 16; fill: 1; color: BarStyle.accent }
    CardLabel { id: t; anchors.verticalCenter: parent.verticalCenter; lit: true }
}
