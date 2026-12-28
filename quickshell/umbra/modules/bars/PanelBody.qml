import QtQuick

// What every popup's content sits in: the same margins, one column, scrolling only when the screen is too small for it.
Flickable {
    id: root
    default property alias content: col.data
    property alias gap: col.spacing
    readonly property int pad: 18
    readonly property real contentWantedHeight: col.implicitHeight + 2 * pad - 2
    anchors.fill: parent
    contentHeight: contentWantedHeight; clip: true; boundsBehavior: Flickable.StopAtBounds
    interactive: contentHeight > height + 1
    onContentYChanged: if (moving) BarState.scrolledAt = Date.now()
    Column { id: col; x: root.pad; y: root.pad - 4; width: root.width - 2 * root.pad; spacing: 10 }
}
