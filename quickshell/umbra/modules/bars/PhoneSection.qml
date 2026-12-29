pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import qs.services

// Your phone: battery, ring it, send files or the clipboard, and how to set it up while there is none. In the left panel and
// in Settings > Extras. Names come from the phone, so they are drawn as plain text.
Column {
    id: root
    spacing: 10
    property bool watching: false
    onWatchingChanged: if (watching) Phone.refresh()
    Component.onCompleted: if (watching) Phone.refresh()
    readonly property bool has: Phone.device !== null
    readonly property var phone: Phone.device ?? ({ id: "", name: "", icon: "smartphone", charge: -1, charging: false })
    readonly property bool here: Phone.phase === "connected"

    component Plain: BarText { textFormat: Text.PlainText; elide: Text.ElideRight }
    component Say: BarText { width: parent.width; wrapMode: Text.WordWrap; color: BarStyle.subtext; font.pixelSize: BarStyle.px(12) }
    component Chip: BarButton {
        id: chip
        property string text
        width: chipText.width + 28; height: 32; radius: 16
        Plain { id: chipText; anchors.centerIn: parent; width: Math.min(implicitWidth, 180); text: chip.text; font.weight: Font.Medium; color: chip.ink }
    }
    component Big: BarButton {
        id: big
        property string icon
        property string text
        width: Math.floor((root.width - 16) / 3); height: 64; radius: BarStyle.radiusMedium
        enabled: root.here; opacity: enabled ? 1 : 0.45
        BarIcon { anchors.horizontalCenter: parent.horizontalCenter; y: 11; name: big.icon; size: 22; fill: 1; color: BarStyle.accent }
        BarText { anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 8 } text: big.text; font.pixelSize: BarStyle.px(12) }
    }
    // one step of the set-up: a number, what to do, and a command to copy
    component Step: Item {
        id: step
        property string n
        property string text
        property string code: ""
        property bool copied: false
        width: root.width; height: stepCol.height
        Rectangle { width: 24; height: 24; radius: 12; color: BarStyle.accentContainer; BarText { anchors.centerIn: parent; text: step.n; font.pixelSize: BarStyle.px(12); font.weight: Font.DemiBold; color: BarStyle.inkOnAccentContainer } }
        Column {
            id: stepCol
            x: 34; width: parent.width - x; spacing: 6; topPadding: 2; bottomPadding: 2
            BarText { width: parent.width; wrapMode: Text.WordWrap; text: step.text }
            Rectangle {
                visible: step.code !== ""
                width: parent.width; height: Math.max(40, codeText.height + 16); radius: BarStyle.radiusSmall; color: BarStyle.cardHigh
                Plain { id: codeText; x: 12; width: parent.width - 60; anchors.verticalCenter: parent.verticalCenter; elide: Text.ElideNone; wrapMode: Text.WrapAtWordBoundaryOrAnywhere; text: step.code; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: BarStyle.px(11) }
                PanelButton { anchors { right: parent.right; rightMargin: 4; verticalCenter: parent.verticalCenter } tone: "plain"; size: 32; icon: step.copied ? "check" : "content_copy"; tip: step.copied ? "Copied" : "Copy"
                    onTapped: { Quickshell.clipboardText = step.code; step.copied = true; uncopy.restart() } }
            }
            Timer { id: uncopy; interval: 2000; onTriggered: step.copied = false }
        }
    }

    // ---- someone wants to pair
    Repeater {
        model: Phone.asking
        delegate: Rectangle {
            id: req
            required property var modelData
            width: root.width; height: reqCol.height + 24; radius: BarStyle.radiusMedium; color: BarStyle.accentContainer
            Column {
                id: reqCol
                x: 14; y: 12; width: parent.width - 28; spacing: 8
                Plain { width: parent.width; text: req.modelData.name + " wants to pair"; font.weight: Font.DemiBold }
                Say { visible: req.modelData.key !== ""; color: BarStyle.text; textFormat: Text.PlainText; text: "Only accept if your phone shows " + req.modelData.key + " too" }
                Row { spacing: 8
                    Chip { tone: "filled"; text: "Accept"; onTapped: Phone.accept(req.modelData.id) }
                    Chip { text: "Reject"; onTapped: Phone.reject(req.modelData.id) } }
            }
        }
    }

    // ---- the phone
    Item {
        visible: root.has
        width: root.width; height: 88
        StatRing {
            id: ring
            readonly property int charge: root.here ? root.phone.charge : -1
            x: 4; size: 64; anchors.verticalCenter: parent.verticalCenter
            icon: root.phone.charging && root.here ? "bolt" : root.phone.icon
            level: Math.max(0, charge / 100); value: charge >= 0 ? charge + "%" : "–"
            warnAt: charge >= 0 && charge <= 15 && !root.phone.charging ? 0 : 2
        }
        Column {
            x: 86; width: parent.width - x; anchors.verticalCenter: parent.verticalCenter; spacing: 2
            Plain { width: parent.width; text: root.phone.name; font.pixelSize: BarStyle.px(16); font.weight: Font.DemiBold }
            Row { spacing: 7
                Rectangle { anchors.verticalCenter: parent.verticalCenter; width: 8; height: 8; radius: 4; color: root.here ? BarStyle.success : BarStyle.faint }
                BarText { text: !root.here ? "Away" : root.phone.charging ? "Connected, charging" : "Connected"; color: BarStyle.subtext } }
        }
    }
    Flow {
        visible: Phone.paired.length > 1
        width: root.width; spacing: 6
        Repeater { model: Phone.paired; delegate: Chip { required property var modelData; text: modelData.name; toggled: modelData.id === root.phone.id; onTapped: Phone.choose(modelData.id) } }
    }
    Row {
        visible: root.has; spacing: 8
        Big { icon: "ring_volume"; text: "Ring"; onTapped: Phone.ring() }
        Big { icon: "upload_file"; text: "Send files"; onTapped: Phone.chooseFiles() }
        Big { icon: "content_paste_go"; text: "Clipboard"; onTapped: Phone.sendClipboard() }
    }
    Say { visible: Phone.phase === "away"; text: "It comes back by itself when both are on the same network." }
    Say { visible: Phone.note !== ""; text: Phone.note; color: Phone.noteBad ? BarStyle.danger : BarStyle.text }

    // ---- set-up
    Say { visible: Phone.phase === "off"; text: "Switched off. Settings, Extras turns it on." }
    Say { visible: Phone.phase === "looking"; text: "Looking for KDE Connect…" }
    Say { visible: Phone.phase === "silent"; text: "KDE Connect is installed but does not answer." }
    Column {
        visible: Phone.phase === "missing" || Phone.phase === "none"
        width: root.width; spacing: 12
        readonly property bool bare: Phone.phase === "missing"
        Step { visible: parent.bare; n: "1"; text: "Install KDE Connect on this computer"; code: "sudo pacman -S kdeconnect" }
        Step { n: parent.bare ? "2" : "1"; text: parent.bare ? "Install the KDE Connect app on your phone" : "Open the KDE Connect app on your phone, on the same network, and pick this computer" }
        Step { n: parent.bare ? "3" : "2"; text: Phone.firewall !== "" ? "Let your phone through the firewall, from your own network only" : "Connect to your network. The firewall command for it shows up here"; code: Phone.firewall }
        Repeater {
            model: Phone.nearby
            delegate: Rectangle {
                id: near
                required property var modelData
                width: root.width; height: 48; radius: BarStyle.radiusMedium; color: BarStyle.cardHigh
                BarIcon { x: 14; anchors.verticalCenter: parent.verticalCenter; name: near.modelData.icon; size: 20; fill: 1 }
                Plain { x: 44; width: go.x - x - 8; anchors.verticalCenter: parent.verticalCenter; text: near.modelData.name + (near.modelData.asked && near.modelData.key !== "" ? "  " + near.modelData.key : "") }
                Chip { id: go; anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter } tone: near.modelData.asked ? "tonal" : "filled"; text: near.modelData.asked ? "Cancel" : "Pair"
                    onTapped: near.modelData.asked ? Phone.reject(near.modelData.id) : Phone.pair(near.modelData.id) }
            }
        }
    }
    Chip { visible: Phone.phase === "missing" || Phone.phase === "silent"; text: Phone.phase === "missing" ? "Look again" : "Try again"; onTapped: Phone.retry() }
}
