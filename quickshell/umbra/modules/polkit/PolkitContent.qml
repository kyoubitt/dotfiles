import QtQuick
import qs.services
import qs.modules.common
import qs.modules.bars

// The admin password popup: what is being asked for, one field, two buttons. Enter submits, Esc cancels.
Item {
    id: root
    readonly property bool hidden: !(PolkitService.flow?.responseVisible ?? false)
    readonly property string message: PolkitService.flow?.message ?? ""

    function submit(): void { PolkitService.submit(field.text) }

    Keys.onEscapePressed: PolkitService.cancel()
    Connections {
        target: PolkitService
        function onInteractionAvailableChanged() {
            if (!PolkitService.interactionAvailable) return
            field.text = ""
            field.forceActiveFocus()
        }
    }

    Rectangle { anchors.fill: parent; color: "black"; opacity: 0.5 * sheet.shown }

    Rectangle {
        id: sheet
        property real shown: 0
        Component.onCompleted: { shown = 1; field.forceActiveFocus() }
        Behavior on shown { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
        anchors.centerIn: parent
        width: 440; height: col.implicitHeight + 48
        radius: BarStyle.radiusSheet
        color: BarStyle.surface
        opacity: shown; scale: 0.97 + 0.03 * shown

        Column {
            id: col
            x: 24; y: 24
            width: parent.width - 48
            spacing: 16

            BarText { text: "Password needed"; font.pixelSize: 20; font.weight: Font.Bold }
            BarText { visible: text.length > 0; width: parent.width; wrapMode: Text.Wrap; text: root.message; color: BarStyle.subtext }

            Rectangle {
                width: parent.width; height: 44
                radius: BarStyle.radiusSmall
                color: BarStyle.card
                opacity: PolkitService.interactionAvailable ? 1 : 0.5
                TextInput {
                    id: field
                    anchors { fill: parent; leftMargin: 14; rightMargin: 14 }
                    verticalAlignment: TextInput.AlignVCenter
                    focus: true
                    clip: true
                    enabled: PolkitService.interactionAvailable
                    echoMode: root.hidden ? TextInput.Password : TextInput.Normal
                    color: BarStyle.text
                    selectionColor: BarStyle.accent
                    font.family: BarStyle.displayFont; font.pixelSize: 15
                    onAccepted: root.submit()
                    Keys.onEscapePressed: PolkitService.cancel()
                }
                BarText {
                    x: 14; anchors.verticalCenter: parent.verticalCenter
                    visible: field.text.length === 0
                    color: BarStyle.faint
                    text: PolkitService.interactionAvailable ? ((PolkitService.flow?.inputPrompt ?? "").trim().replace(/:$/, "") || "Password") : "Checking"
                }
            }

            Row {
                anchors.right: parent.right
                spacing: 8
                Repeater {
                    model: [{ label: "Cancel", main: false }, { label: "Allow", main: true }]
                    delegate: Rectangle {
                        id: btn
                        required property var modelData
                        width: label.implicitWidth + 36; height: 38
                        radius: BarStyle.radiusSmall
                        color: modelData.main ? BarStyle.accent : (area.containsMouse ? BarStyle.cardHigh : BarStyle.card)
                        BarText { id: label; anchors.centerIn: parent; text: btn.modelData.label; font.weight: Font.DemiBold; color: btn.modelData.main ? BarStyle.onAccent : BarStyle.text }
                        MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: btn.modelData.main ? root.submit() : PolkitService.cancel() }
                    }
                }
            }
        }
    }
}
