import QtQuick
import QtQml
import Quickshell
import qs.services

// The wallpaper behind the lock screen and the power menu (LockBackdrop), kept loaded in the same size, so neither ever waits
// for a large picture.
Scope {
    Instantiator {
        model: Quickshell.screens
        delegate: Image {
            required property var modelData
            visible: false; asynchronous: true; fillMode: Image.PreserveAspectCrop
            source: Wallpapers.effectiveWallpaperUrl; sourceSize: Qt.size(modelData.width, modelData.height)
        }
    }
}
