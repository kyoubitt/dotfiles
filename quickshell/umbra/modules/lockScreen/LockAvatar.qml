import QtQuick
import QtQuick.Effects
import qs.modules.common
import qs.modules.common.functions
import qs.modules.bars
import qs.services

// Your profile picture in a rounded square. Tries the configured picture, then AccountsService, ~/.face and ~/.face.icon;
// shows the first letter of your name when none of them load.
Item {
    id: root

    property real size: 100
    property bool round: false
    readonly property real corner: round ? size / 2 : Math.round(size * 0.24)

    readonly property var candidates: [
        Config.options?.account?.avatar ?? "",
        Directories.userAvatarPathAccountsService,
        Directories.userAvatarPathRicersAndWeirdSystems,
        Directories.userAvatarPathRicersAndWeirdSystems2,
    ].filter(p => p && p.length > 0)

    property int tryIndex: 0
    onCandidatesChanged: tryIndex = 0

    implicitWidth: size
    implicitHeight: size

    Rectangle { anchors.fill: parent; visible: picture.status !== Image.Ready; radius: root.corner; color: ColorUtils.applyAlpha(ScreenColors.accent, 0.2) }

    Image {
        id: picture
        anchors.fill: parent
        visible: false
        asynchronous: true
        fillMode: Image.PreserveAspectCrop
        sourceSize: Qt.size(root.size, root.size)
        mipmap: true
        smooth: true
        antialiasing: true
        source: root.tryIndex < root.candidates.length ? "file://" + root.candidates[root.tryIndex] : ""
        // A missing file errors; move on to the next candidate.
        onStatusChanged: if (status === Image.Error) root.tryIndex += 1
    }

    Item {
        id: mask
        anchors.fill: picture
        visible: false
        layer.enabled: true
        layer.smooth: true
        layer.samples: 4
        Rectangle { anchors.fill: parent; radius: root.corner; antialiasing: true }
    }

    MultiEffect {
        anchors.fill: picture
        source: picture
        maskEnabled: true
        maskSource: mask
        visible: picture.status === Image.Ready
    }

    // centred by its drawn shape: a line of text keeps room under it for tails a capital does not have
    TextMetrics { id: ink; font: letter.font; text: letter.text }
    LockText {
        id: letter
        x: Math.round(root.width / 2 - ink.tightBoundingRect.x - ink.tightBoundingRect.width / 2)
        y: Math.round(root.height / 2 - baselineOffset - ink.tightBoundingRect.y - ink.tightBoundingRect.height / 2)
        visible: picture.status !== Image.Ready
        readonly property string from: Config.options?.account?.name || SystemInfo.username
        text: from.length > 0 ? from[0].toUpperCase() : "?"
        color: ScreenColors.accent
        font.pixelSize: root.size * 0.44
        font.bold: true
    }
}
