import QtQuick
import QtQuick.Layouts

// The power button in the corner and its three lines, each held to act (serpantinum's LockPowerControls).
Item {
    id: root
    property bool shown: false
    property bool open: false
    signal run(string kind)
    onShownChanged: if (!shown) open = false
    width: 320; height: 48
    opacity: shown ? 1 : 0; visible: opacity > 0.01
    Behavior on opacity { NumberAnimation { duration: 400; easing.type: Easing.OutCubic } }

    IconButton {
        anchors.right: parent.right
        size: 48; cornerRadius: LockTheme.borderRadius; iconFontSize: 20
        buttonIcon: root.open ? "󰅖" : "󰐥"
        accentColor: root.open ? Qt.alpha(LockTheme.base, 0.8) : LockTheme.glass
        textColor: root.open ? LockTheme.text : LockTheme.red
        onClicked: root.open = !root.open
    }
    Rectangle {
        anchors { right: parent.right; bottom: parent.top; bottomMargin: 16 }
        width: 320; height: root.open ? menu.implicitHeight + 24 : 0; radius: LockTheme.borderRadius; clip: true
        color: Qt.alpha(LockTheme.base, 0.82); opacity: root.open ? 1 : 0; visible: height > 0 && opacity > 0
        Behavior on height { NumberAnimation { duration: 340; easing.type: Easing.OutBack; easing.overshoot: 1.15 } }
        Behavior on opacity { NumberAnimation { duration: 250; easing.type: Easing.OutCubic } }
        ColumnLayout {
            id: menu
            anchors { top: parent.top; left: parent.left; right: parent.right; margins: 12 }
            spacing: 8
            Line { buttonIcon: "󰒲"; buttonText: "Suspend"; kind: "sleep"; accentColor: LockTheme.mauve; fillDuration: 1100 }
            Line { buttonIcon: "󰑓"; buttonText: "Reboot"; kind: "restart"; accentColor: LockTheme.blue; fillDuration: 1200 }
            Line { buttonIcon: "󰐥"; buttonText: "Power off"; kind: "off"; accentColor: LockTheme.red; fillDuration: 2000 }
        }
    }
    component Line: FillButton {
        property string kind
        Layout.fillWidth: true; baseColor: LockTheme.over(LockTheme.base, 0.1); hoverColor: LockTheme.over(LockTheme.base, 0.18)
        onTriggered: { root.open = false; root.run(kind) }
    }
}
