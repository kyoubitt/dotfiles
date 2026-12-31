import QtQuick
import qs.modules.music

// Maximise and close (niri has no minimising).
Row {
    id: root
    signal closeWindow()
    readonly property var win: root.Window.window
    spacing: 4
    property bool sizes: true
    IconButton { visible: root.sizes; icon: root.win?.maximized ? "filter_none" : "crop_square"; size: 18; tip: root.win?.maximized ? "Smaller" : "Maximise"; onTapped: if (root.win) root.win.maximized = !root.win.maximized }
    IconButton { icon: "close"; tip: "Close Orbit"; onTapped: root.closeWindow() }
}
