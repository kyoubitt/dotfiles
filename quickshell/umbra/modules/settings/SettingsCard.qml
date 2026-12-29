import QtQuick
import qs.modules.bars

// A group of settings: its name and the rows under it, stacked, on the glass of the window.
Item {
    id: group

    property string title: ""
    default property alias rows: col.data

    width: parent ? parent.width : 400
    height: (title.length > 0 ? 34 : 0) + col.height

    BarText {
        visible: group.title.length > 0
        x: 6; y: 0
        text: group.title
        font.pixelSize: BarStyle.px(18); font.weight: Font.Bold
    }
    Column {
        id: col
        y: group.title.length > 0 ? 34 : 0
        width: group.width; spacing: 6
    }
}
