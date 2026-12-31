import QtQuick
import qs.services
import qs.modules.common
import qs.modules.bars

// What is being asked for in plain words, one round field, Cancel and Allow. Enter allows, Esc cancels. polkit itself does
// the checking; this only shows it.
Item {
    id: root
    readonly property alias pane: pane
    readonly property var flow: PolkitService.flow
    readonly property bool ready: PolkitService.interactionAvailable
    readonly property string action: flow?.actionId ?? ""
    readonly property string message: flow?.message ?? ""
    property bool details: false
    property bool wrong: false
    property bool peek: false
    // the usual ones in plain words; anything else keeps its own text
    readonly property var plain: [
        [/^net\.reactivated\.fprint\.device\.(enroll|setusername)/, "Save or remove a finger", "fingerprint"],
        [/^net\.reactivated\.fprint/, "Use the fingerprint reader", "fingerprint"],
        [/^org\.freedesktop\.udisks2\.(filesystem|encrypted)/, "Open a drive", "hard_drive"],
        [/^org\.freedesktop\.udisks2/, "Change a drive", "hard_drive"],
        [/^org\.freedesktop\.systemd1/, "Start or stop a system service", "settings"],
        [/^org\.freedesktop\.login1\.(power-off|halt)/, "Turn the laptop off", "power_settings_new"],
        [/^org\.freedesktop\.login1\.reboot/, "Restart the laptop", "restart_alt"],
        [/^org\.freedesktop\.login1\.(suspend|hibernate)/, "Put the laptop to sleep", "bedtime"],
        [/^org\.freedesktop\.(NetworkManager|network1)|^net\.connman/, "Change the network", "wifi"],
        [/^org\.freedesktop\.timedate1/, "Change the date or time", "schedule"],
        [/^org\.freedesktop\.locale1/, "Change the language or keyboard", "keyboard"],
        [/^org\.freedesktop\.hostname1/, "Change the laptop's name", "laptop"],
        [/^org\.freedesktop\.(packagekit|policykit\.pkexec\.pamac)|^org\.manjaro\.pamac/, "Install or remove programs", "package_2"],
        [/^org\.freedesktop\.accounts/, "Change an account", "person"]
    ]
    readonly property var said: plain.find(p => p[0].test(action)) ?? null
    readonly property string title: said ? said[1] : "Allow this?"
    readonly property string hint: (flow?.supplementaryMessage ?? "").trim()

    function allow(): void { if (!ready || field.text.length === 0) return; wrong = false; PolkitService.submit(field.text) }
    function fresh(): void { field.text = ""; field.forceActiveFocus() }
    function cancel(): void { PolkitService.cancel() }

    Component.onCompleted: { shown = 1; field.forceActiveFocus() }
    onActionChanged: { wrong = false; details = false; peek = false }
    onReadyChanged: if (ready) fresh()
    Connections { target: PolkitService; function onRefused() { root.wrong = true; root.fresh(); shake.restart() } }

    property real shown: 0
    Behavior on shown { NumberAnimation { duration: BarStyle.motionNormal; easing.type: BarStyle.settle } }

    Rectangle { anchors.fill: parent; color: "black"; opacity: 0.55 * Math.min(1, root.shown) }
    MouseArea { anchors.fill: parent; onClicked: field.forceActiveFocus() }

    Item {
        id: pane
        width: 440; height: col.height + 56
        x: Math.round((parent.width - width) / 2) + sway; y: Math.round((parent.height - height) / 2 + 26 * (1 - root.shown))
        opacity: Math.min(1, root.shown)
        property real sway: 0
        Behavior on height { NumberAnimation { duration: BarStyle.motionFast; easing.type: Easing.OutCubic } }
        SequentialAnimation {
            id: shake
            NumberAnimation { target: pane; property: "sway"; to: -14; duration: 55 }
            NumberAnimation { target: pane; property: "sway"; to: 12; duration: 75 }
            NumberAnimation { target: pane; property: "sway"; to: -8; duration: 75 }
            NumberAnimation { target: pane; property: "sway"; to: 0; duration: 130; easing.type: Easing.OutCubic }
        }
        // never see-through, in Clear neither: what is behind it must never mix with what you are asked
        SoftWallpaper { id: wall; screen: Qt.size(root.width, root.height); on: !BarStyle.solid }
        GlassPane { anchors.fill: parent; radius: BarStyle.radiusPane; color: wall.ready ? BarStyle.glass : BarStyle.ground; backdrop: wall.ready ? wall : null; bend: 0; origin: Qt.point(pane.x, pane.y) }
        MouseArea { anchors.fill: parent; onClicked: field.forceActiveFocus() }

        Column {
            id: col
            x: 28; y: 28; width: parent.width - 56; spacing: 0
            Item {
                width: parent.width; height: 96
                Eclipse { anchors.centerIn: parent; width: 72; light: root.wrong ? BarStyle.danger : BarStyle.accent }
                BarIcon { anchors.centerIn: parent; name: root.said ? root.said[2] : "key"; size: 28; fill: 1; color: root.wrong ? BarStyle.danger : BarStyle.accent }
            }
            Item { width: 1; height: 12 }
            BarText { width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; text: root.title; font.family: BarStyle.displayFont; font.pixelSize: BarStyle.px(22); font.weight: Font.Bold }
            Item { width: 1; height: 4 }
            BarText {
                width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; maximumLineCount: 4; elide: Text.ElideRight; color: BarStyle.subtext
                text: root.said ? "Type your password to allow it." : root.message || "Something wants to change your system."
            }
            Item { width: 1; height: 20 }

            Rectangle {
                width: parent.width; height: 50; radius: 25
                color: BarStyle.cardHigh
                border.width: 2; border.color: root.wrong ? BarStyle.danger : field.activeFocus ? BarStyle.accent : "transparent"
                Behavior on border.color { ColorAnimation { duration: BarStyle.motionFast } }
                BarIcon { id: lead; x: 18; anchors.verticalCenter: parent.verticalCenter; name: BarState.capsOn ? "keyboard_capslock" : "lock"; size: 18; fill: 1; color: BarState.capsOn ? BarStyle.accent : BarStyle.subtext }
                TextInput {
                    id: field
                    anchors { fill: parent; leftMargin: 48; rightMargin: 56 }
                    verticalAlignment: TextInput.AlignVCenter
                    clip: true
                    readOnly: !root.ready
                    echoMode: root.peek || (root.flow?.responseVisible ?? false) ? TextInput.Normal : TextInput.Password
                    passwordCharacter: "●"
                    color: root.ready ? BarStyle.text : BarStyle.faint
                    selectionColor: BarStyle.accent
                    renderType: Text.NativeRendering
                    font.family: Appearance.font.family.expressive; font.pixelSize: BarStyle.px(16)
                    onTextEdited: root.wrong = false
                    onAccepted: root.allow()
                    Keys.onEscapePressed: root.cancel()
                }
                BarText {
                    x: 48; anchors.verticalCenter: parent.verticalCenter; visible: field.text.length === 0; color: BarStyle.subtext
                    text: !root.ready ? "Checking" : (root.flow?.inputPrompt ?? "").trim().replace(/:$/, "") || "Password"
                }
                PanelButton { anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter } visible: field.text.length > 0 && root.ready; tone: "plain"; size: 36; radius: 18; icon: root.peek ? "visibility_off" : "visibility"; onTapped: { root.peek = !root.peek; field.forceActiveFocus() } }
            }
            // one line for what went wrong, or what the reader says
            Item {
                width: parent.width; height: note.text === "" ? 16 : note.height + 20
                BarText { id: note; anchors.centerIn: parent; width: parent.width - 20; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap
                    text: (root.wrong ? "That password is not right. Try again." : root.hint) + (BarState.capsOn ? (root.wrong || root.hint ? " " : "") + "Caps Lock is on." : "")
                    color: root.wrong || (root.flow?.supplementaryIsError ?? false) ? BarStyle.danger : BarStyle.subtext }
            }

            Row {
                width: parent.width; spacing: 10
                Repeater {
                    model: [{ label: "Cancel", main: false }, { label: "Allow", main: true }]
                    delegate: BarButton {
                        id: btn
                        required property var modelData
                        tone: modelData.main ? "filled" : "tonal"
                        width: (parent.width - 10) / 2; height: 44; radius: 22
                        opacity: !modelData.main || (root.ready && field.text.length > 0) ? 1 : 0.5
                        onTapped: modelData.main ? root.allow() : root.cancel()
                        BarText { anchors.centerIn: parent; text: btn.modelData.label; font.pixelSize: BarStyle.px(15); font.weight: Font.DemiBold; color: btn.ink }
                    }
                }
            }
            Item { width: 1; height: 8 }
            BarButton {
                id: more
                anchors.horizontalCenter: parent.horizontalCenter
                tone: "plain"; width: moreRow.width + 24; height: 32; radius: 16
                onTapped: { root.details = !root.details; field.forceActiveFocus() }
                Row { id: moreRow; anchors.centerIn: parent; spacing: 4
                    BarText { text: "Details"; color: BarStyle.subtext }
                    BarIcon { anchors.verticalCenter: parent.verticalCenter; name: "keyboard_arrow_down"; size: 18; color: BarStyle.subtext; rotation: root.details ? 180 : 0; Behavior on rotation { NumberAnimation { duration: BarStyle.motionFast } } } }
            }
            Column {
                visible: root.details; width: parent.width; spacing: 4; topPadding: 6
                BarText { width: parent.width; wrapMode: Text.Wrap; text: root.message; color: BarStyle.subtext }
                BarText { width: parent.width; wrapMode: Text.WrapAnywhere; text: root.action; color: BarStyle.faint; font.pixelSize: BarStyle.px(12) }
            }
        }
    }
}
