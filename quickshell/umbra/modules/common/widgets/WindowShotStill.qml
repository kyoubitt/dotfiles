import QtQuick
import Quickshell.Widgets
import qs.services

ClippingRectangle {
    id: still
    property Item shot: null
    readonly property bool ready: picture.status === Image.Ready
    anchors.fill: parent; radius: shot?.radius ?? 0; color: "transparent"
    Image {
        id: picture
        anchors.fill: parent; source: still.shot ? WindowPreviewService.getPreviewUrl(still.shot.win) : ""; sourceSize.width: 960
        fillMode: Image.PreserveAspectCrop; verticalAlignment: Image.AlignTop; asynchronous: true; cache: false; retainWhileLoading: true
    }
}
