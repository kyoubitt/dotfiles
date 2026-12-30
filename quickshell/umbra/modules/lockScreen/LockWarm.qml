import QtQuick
import QtQml
import Quickshell
import qs.services

// The two pictures behind the lock screen (LockBackdrop: the soft one; the power menu's, sharp), kept loaded in the same sizes, so locking never
// waits for a large wallpaper.
Scope {
    Instantiator {
        model: Quickshell.screens
        delegate: Item {
            id: one
            required property var modelData
            Repeater {
                model: [1, 4]
                Image { required property int modelData; visible: false; asynchronous: true; mipmap: modelData === 4; fillMode: Image.PreserveAspectCrop
                    source: Wallpapers.effectiveWallpaperUrl; sourceSize: Qt.size(Math.round(one.modelData.width / modelData), Math.round(one.modelData.height / modelData)) }
            }
        }
    }
}
