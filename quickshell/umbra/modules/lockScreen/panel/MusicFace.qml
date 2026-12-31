import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import QtQuick.Effects
import Quickshell
import Quickshell.Services.Mpris
import qs.modules.bars.core

Item {
    id: root
    anchors.fill: parent

    property bool previewMode: false
    property real surfaceOpacity: 1.0

    
    property real minWidth: 150
    property real minHeight: 64
    property real maxWidth: 800
    property real maxHeight: 300
    property real minAspect: 2.4
    property real maxAspect: 4.4

    property real dynMargin: Math.max(6, Math.min(24, root.height * 0.12))
    property real dynSpacing: Math.max(4, Math.min(20, root.height * 0.08))
    property real btnSize: Math.max(18, Math.min(56, root.height * 0.24))
    property real iconSize: Math.round(btnSize * 0.6)
    property real titleSize: Math.max(10, Math.min(24, root.height * 0.155))
    property real subSize: Math.max(8, Math.min(16, root.height * 0.115))

    property bool showArt: true
    property bool showTime: true
    property bool showArtist: true
    property bool showBars: true
    property bool showVisualizer: true

    property bool isVisVisible: visible && showBars && showVisualizer && !previewMode

    SubscriptionGate {
        id: spectrumGate
        target: LockStats
        acquire: "dance"
        release: "rest"
        wanted: root.isVisVisible
    }

    function updateVisibility() {
        if (height >= 65 && width >= 180) showArt = true;
        else if (height <= 58 || width <= 170) showArt = false;

        if (height >= 85) showTime = true;
        else if (height <= 76) showTime = false;

        if (height >= 65) showArtist = true;
        else if (height <= 58) showArtist = false;

        if (height >= 55) showBars = true;
        else if (height <= 48) showBars = false;
    }

    Component.onCompleted: updateVisibility()

    onHeightChanged: updateVisibility()
    onWidthChanged: updateVisibility()

    property var player: MprisController.activePlayer
    property bool allowed: true
    property bool isMediaActive: allowed && player !== null && player.playbackState !== MprisPlaybackState.Stopped && player.trackTitle !== ""

    property int barCount: 40
    property real barSpacing: Math.max(2, Math.floor(width * 0.008))
    property real qWidth: Math.round(width / 20) * 20
    property int activeBars: Math.min(barCount, Math.max(4, Math.floor(qWidth / (5 + barSpacing))))

    function formatTime(sec) {
        sec = Math.floor(sec || 0);
        let m = Math.floor(sec / 60), s = sec % 60;
        return (m < 10 ? "0" : "") + m + ":" + (s < 10 ? "0" : "") + s;
    }

    Rectangle {
        id: bgContainer
        anchors.fill: parent
        color: Qt.alpha(LockTheme.surface0, LockTheme.elementOpacity * root.surfaceOpacity)
        radius: LockTheme.borderRadius

        Rectangle {
            id: bgMask
            anchors.fill: parent
            radius: bgContainer.radius
            visible: false
            layer.enabled: root.visible && root.showBars && root.showVisualizer && width > 0 && height > 0
        }

        Item {
            anchors.fill: parent
            visible: root.showBars && root.showVisualizer
            layer.enabled: bgMask.layer.enabled
            layer.effect: MultiEffect {
                maskEnabled: true
                maskSource: bgMask
                maskThresholdMin: 0.5
                maskSpreadAtMin: 1.0
            }

            Visualizer {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: Math.max(20, parent.height * 0.55)
                active: spectrumGate.active
                count: root.activeBars
                spacing: root.barSpacing
                rise: 0.5
                fall: 0.5
                color: LockTheme.mauve

                maxLength: height * 0.85 * 0.55
                opacityBase: 0.08
                opacityRange: 0.12 * 0.55
            }
        }

        Item {
            anchors.fill: parent
            anchors.margins: root.dynMargin

            Rectangle {
                id: artRect
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                width: root.showArt ? Math.min(200, root.height - root.dynMargin * 2) : 0
                height: width
                radius: LockTheme.borderRadius
                color: Qt.alpha(LockTheme.surface1, LockTheme.elementOpacity)
                visible: root.showArt

                Text {
                    anchors.centerIn: parent
                    text: "󰎈"
                    font.family: LockTheme.iconFont
                    font.pixelSize: parent.width * 0.35
                    color: LockTheme.subtext0
                    visible: !root.isMediaActive || !MprisController.coverUrl
                }

                Rectangle {
                    id: artMask
                    anchors.fill: parent
                    radius: artRect.radius
                    visible: false
                    layer.enabled: root.visible && root.showArt && artImg.opacity > 0.001 && width > 0 && height > 0
                }

                Item {
                    id: artMaskedContainer
                    anchors.fill: parent
                    visible: artImg.opacity > 0.001
                    layer.enabled: artMask.layer.enabled
                    layer.effect: MultiEffect {
                        maskEnabled: true
                        maskSource: artMask
                        maskThresholdMin: 0.5
                        maskSpreadAtMin: 1.0
                    }

                    BoundedImage {
                        id: artImg
                        anchors.fill: parent
                        source: (root.isMediaActive && MprisController.coverUrl) ? (MprisController.coverUrl.startsWith("file://") || MprisController.coverUrl.startsWith("http") ? MprisController.coverUrl : "file://" + MprisController.coverUrl) : ""
                        fillMode: Image.PreserveAspectCrop
                        opacity: (root.isMediaActive && status === Image.Ready && MprisController.coverUrl !== "") ? 1.0 : 0.0
                        Behavior on opacity { NumberAnimation { duration: 250 } }
                    }
                }
            }

            Item {
                id: detailsColumn
                anchors.left: root.showArt ? artRect.right : parent.left
                anchors.leftMargin: root.showArt ? root.dynSpacing : 0
                anchors.right: parent.right
                anchors.top: root.showArt ? artRect.top : parent.top
                anchors.bottom: root.showArt ? artRect.bottom : parent.bottom

                MarqueeText {
                    id: titleClip
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    text: root.isMediaActive ? (MprisController.trackTitle || "Unknown track") : "Nothing is playing"
                    color: LockTheme.text
                    font.family: LockTheme.fontFamily
                    font.weight: Font.DemiBold
                    font.pixelSize: root.titleSize
                    marqueeSpacing: 30
                    active: root.isMediaActive
                }

                Text {
                    id: artistText
                    anchors.top: titleClip.bottom
                    anchors.topMargin: Math.max(1, root.dynSpacing * 0.2)
                    anchors.left: parent.left
                    anchors.right: parent.right
                    text: root.isMediaActive ? (MprisController.trackArtist || "Unknown artist") : ""
                    font.family: LockTheme.fontFamily
                    font.weight: Font.Medium
                    font.pixelSize: root.subSize
                    color: LockTheme.subtext1
                    elide: Text.ElideRight
                    visible: root.isMediaActive && root.showArtist
                }

                RowLayout {
                    id: controlsRow
                    anchors.bottom: parent.bottom
                    anchors.left: parent.left
                    spacing: Math.max(2, root.dynSpacing * 0.5)

                    IconButton {
                        Layout.preferredWidth: root.btnSize
                        Layout.preferredHeight: root.btnSize
                        Layout.minimumWidth: 0
                        Layout.minimumHeight: 0
                        cornerRadius: Math.max(4, root.btnSize * 0.2)
                        buttonIcon: "󰒮"
                        iconFontSize: root.iconSize
                        accentColor: LockTheme.surface1
                        textColor: isHoveredOrHighlighted ? LockTheme.text : LockTheme.overlay2
                        onClicked: if (MprisController.canGoPrevious) MprisController.previous()
                    }

                    Item {
                        Layout.preferredWidth: root.btnSize
                        Layout.preferredHeight: root.btnSize
                        Layout.minimumWidth: 0
                        Layout.minimumHeight: 0

                        IconButton {
                            anchors.fill: parent
                            cornerRadius: Math.max(4, root.btnSize * 0.2)
                            buttonIcon: (root.isMediaActive && MprisController.isPlaying) ? "󰏤" : "󰐊"
                            iconFontSize: root.iconSize
                            accentColor: LockTheme.surface1
                            textColor: (isHoveredOrHighlighted ? LockTheme.green : LockTheme.text)
                            onClicked: if (root.player) MprisController.togglePlaying()
                        }
                    }

                    IconButton {
                        Layout.preferredWidth: root.btnSize
                        Layout.preferredHeight: root.btnSize
                        Layout.minimumWidth: 0
                        Layout.minimumHeight: 0
                        cornerRadius: Math.max(4, root.btnSize * 0.2)
                        buttonIcon: "󰒭"
                        iconFontSize: root.iconSize
                        accentColor: LockTheme.surface1
                        textColor: isHoveredOrHighlighted ? LockTheme.text : LockTheme.overlay2
                        onClicked: if (MprisController.canGoNext) MprisController.next()
                    }
                }

                Item {
                    id: middleArea
                    anchors.top: artistText.visible ? artistText.bottom : titleClip.bottom
                    anchors.bottom: controlsRow.top
                    anchors.left: parent.left
                    anchors.right: parent.right

                    RowLayout {
                        id: seekRow
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left
                        anchors.right: parent.right
                        height: Math.max(14, Math.round(root.subSize * 1.2))
                        spacing: Math.max(4, root.dynSpacing * 0.4)
                        visible: root.showTime && root.isMediaActive

                        Text {
                            text: root.isMediaActive && root.player ? root.formatTime(MprisController.livePosition) : "--:--"
                            font.family: LockTheme.fontFamily
                            font.weight: Font.Bold
                            font.pixelSize: Math.max(7, root.subSize * 0.85)
                            color: LockTheme.subtext0
                            verticalAlignment: Text.AlignVCenter
                            Layout.alignment: Qt.AlignVCenter
                        }

                        WavySeekBar {
                            id: progBar
                            Layout.fillWidth: true
                            Layout.preferredHeight: Math.max(14, Math.round(root.subSize * 1.2))
                            Layout.maximumHeight: Math.max(14, Math.round(root.subSize * 1.2))
                            Layout.minimumWidth: 0
                            Layout.alignment: Qt.AlignVCenter
                            from: 0.0
                            to: root.player ? root.player.length : 100.0
                            value: MprisController.livePosition
                            playing: root.isMediaActive && MprisController.isPlaying
                            waveColor: LockTheme.mauve

                            property bool seekPending: false

                            Timer {
                                id: seekTimer
                                interval: 1000
                                onTriggered: progBar.seekPending = false
                            }

                            Connections {
                                target: MprisController
                                function onLivePositionChanged() {
                                    if (!progBar.isDragging && !progBar.seekPending) {
                                        progBar.value = MprisController.livePosition;
                                    }
                                }
                            }

                            onMoved: val => {
                                if (root.player && root.player.canSeek) {
                                    progBar.seekPending = true;
                                    seekTimer.restart();
                                    progBar.value = val;
                                    root.player.position = val;
                                }
                            }
                        }

                        Text {
                            text: root.isMediaActive && root.player ? root.formatTime(root.player.length) : "--:--"
                            font.family: LockTheme.fontFamily
                            font.weight: Font.Bold
                            font.pixelSize: Math.max(7, root.subSize * 0.85)
                            color: LockTheme.subtext0
                            verticalAlignment: Text.AlignVCenter
                            Layout.alignment: Qt.AlignVCenter
                        }
                    }
                }
            }
        }
    }
}
