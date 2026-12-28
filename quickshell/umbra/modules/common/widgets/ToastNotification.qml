import QtQuick
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects as GE
import Quickshell
import Quickshell.Io
import qs.modules.common
import qs.modules.common.functions
import qs.services
import qs.modules.bars

Item {
    id: root
    
    property string title: ""
    property string message: ""
    property string icon: "info"
    property bool isError: false
    property int duration: 3000
    property string source: "system" // "quickshell" or "niri"
    // Wallust-synced, matching the notification card's own accent choice
    // (WNotificationGroup/WNotificationItem) rather than the old Material
    // pipeline's colPrimary, which read as washed-out/near-white.
    property color accentColor: WallustColors.cyan

    // This toast window's own absolute screen origin (fixed, set by
    // ToastManager.qml) - composed with this card's own position within
    // that window (via mapToItem) to align backdrop blur correctly even as
    // toasts stack/reorder.
    property real windowScreenX: 0
    property real windowScreenY: 0

    signal dismissed()
    signal copyRequested()

    property bool copied: false

    implicitWidth: card.width
    implicitHeight: card.height

    // A soft, growing hover-circle icon button - the same recipe as
    // DockFlatIcon/NotifIconButton, replacing RippleButton (shared with 8
    // other files, so not edited in place) for this toast's own buttons.
    component ToastIconButton: Item {
        id: iconBtn
        property int baseSize: 20
        property int hoverSize: 26
        readonly property bool hovered: mouse.containsMouse
        signal clicked()

        implicitWidth: hoverSize
        implicitHeight: hoverSize

        Rectangle {
            anchors.centerIn: parent
            width: iconBtn.hovered ? iconBtn.hoverSize : iconBtn.baseSize
            height: width
            radius: height / 2
            antialiasing: true
            color: iconBtn.hovered ? ColorUtils.applyAlpha(BarStyle.text, 0.12) : "transparent"
            Behavior on width { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
        }

        MouseArea {
            id: mouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: iconBtn.clicked()
        }
    }

    Rectangle {
        id: card
        width: contentLayout.implicitWidth + 32
        height: contentLayout.implicitHeight + 20
        radius: BarStyle.radiusMedium
        antialiasing: true
        readonly property color tone: root.isError ? BarStyle.danger : BarStyle.accent
        color: "transparent"
        GlassPane { anchors.fill: parent; radius: card.radius }

        MouseArea {
            id: mouseArea
            anchors.fill: parent
            hoverEnabled: true
            onClicked: root.dismissed()
        }
        
        RowLayout {
            id: contentLayout
            anchors.centerIn: parent
                        spacing: 10
            
            BarIcon { Layout.alignment: Qt.AlignVCenter; name: root.icon; size: 20; color: card.tone }

            // Content
            ColumnLayout {
                spacing: 2
                Layout.maximumWidth: 400

                BarText {
                    text: root.title
                    color: BarStyle.text
                }

                Text {
                    visible: root.message !== ""
                    text: root.message.length > 100 ? root.message.substring(0, 100) + "..." : root.message
                    font.family: BarStyle.displayFont
                    font.pixelSize: 12
                    renderType: Text.NativeRendering
                    color: ColorUtils.applyAlpha(BarStyle.text, 0.7)
                    wrapMode: Text.WordWrap
                    Layout.maximumWidth: 350
                }
            }

            // Copy button (only for errors with message)
            ToastIconButton {
                visible: root.isError && root.message !== ""
                baseSize: 20
                hoverSize: 26
                onClicked: {
                    console.log("[Toast] Copying to clipboard:", root.message.substring(0, 50))
                    copyProcess.running = true
                    root.copied = true
                    copyResetTimer.restart()
                }

                Process {
                    id: copyProcess
                    command: ["wl-copy", root.message]
                }

                BarIcon { anchors.centerIn: parent; name: root.copied ? "check" : "content_copy"; size: 16; color: BarStyle.text }

                StyledToolTip {
                    text: root.copied ? "Copied!" : "Copy error"
                }
            }

            // Close button
            ToastIconButton {
                visible: mouseArea.containsMouse
                baseSize: 20
                hoverSize: 26
                onClicked: root.dismissed()
                BarIcon { anchors.centerIn: parent; name: "close"; size: 16; color: BarStyle.text }
            }
        }
        
        // Auto-dismiss, paused while hovered - the old progress bar under
        // the text is gone, this is just its timer.
        Timer {
            interval: root.duration
            running: !mouseArea.containsMouse
            onTriggered: root.dismissed()
        }
    }

    Timer {
        id: copyResetTimer
        interval: 2000
        onTriggered: root.copied = false
    }
}
