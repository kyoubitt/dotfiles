import QtQuick
import qs.services

// A picture of one open window. With the plugin (quickshell/plugin) it comes straight from the graphics card, and `live`
// keeps it moving; without it, it is the last screenshot. `ready`: there is something to see.
Item {
    id: root
    property int win: -1
    property bool live: false
    property real radius: 0
    readonly property bool ready: view.item?.ready ?? false
    Loader {
        id: view
        anchors.fill: parent; source: WindowPreviewService.direct ? "WindowShotLive.qml" : "WindowShotStill.qml"
        onLoaded: item.shot = root
    }
}
