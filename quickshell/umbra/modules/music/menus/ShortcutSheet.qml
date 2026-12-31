import QtQuick
import qs.modules.music

// Every key, on ?.
Sheet {
    id: root
    shown: MusicStore.helpOpen
    onClosed: MusicStore.helpOpen = false
    box.width: Math.min(1040, width - 32); box.height: Math.min(height - 48, keys.height + 72)
    Label { x: 28; y: 16; height: 36; size: 20; text: "Shortcuts" }
    IconButton { x: parent.width - 52; y: 12; icon: "close"; tip: "Close"; onTapped: MusicStore.helpOpen = false }
    Flickable { x: 28; y: 52; width: parent.width - 56; height: parent.height - 60; contentHeight: keys.height + 12; clip: true; boundsBehavior: Flickable.StopAtBounds
        ShortcutList { id: keys; width: parent.width } }
}
