import QtQuick
import qs.services

// Settings > Fingerprint: the saved fingers, and a guided way to add one. The print fills with every good touch.
Item {
    id: root
    readonly property var fp: Fingerprint
    readonly property bool ready: fp.reader === "ready"
    readonly property bool shown: fp.phase !== "idle"
    property bool choosing: false
    implicitHeight: body.height

    Component.onCompleted: fp.refresh()
    Component.onDestruction: if (fp.busy || fp.phase !== "idle") fp.cancel()

    component Go: BarButton {
        id: go
        property string label: ""
        width: goText.implicitWidth + 32; height: 36; radius: BarStyle.radiusSmall
        Rectangle { visible: go.tone !== "filled"; anchors.fill: parent; radius: go.radius; color: go.hovered ? BarStyle.border : BarStyle.cardHigh }
        BarText { id: goText; anchors.centerIn: parent; text: go.label; color: go.ink; font.weight: Font.DemiBold }
    }

    Column {
        id: body
        width: parent.width; spacing: 22

        Row {
            spacing: 28
            // the print: a dim one, and the lit part rising in it
            Rectangle {
                width: 176; height: 176; radius: BarStyle.radiusLarge; color: BarStyle.surface
                BarIcon { id: dim; anchors.centerIn: parent; name: root.ready || root.fp.reader === "" ? "fingerprint" : "fingerprint_off"; size: 128; color: BarStyle.faint }
                Item {
                    x: dim.x; width: dim.width; clip: true
                    height: dim.height * lit; y: dim.y + dim.height - height
                    property real lit: root.fp.phase === "touch" || (root.fp.phase !== "idle" && !root.fp.fingers.includes(root.fp.finger)) ? Math.min(1, root.fp.passed / root.fp.stages) : (root.fp.fingers.length > 0 ? 1 : 0)
                    Behavior on lit { NumberAnimation { duration: 350; easing.type: Easing.OutCubic } }
                    visible: root.ready
                    BarIcon { y: parent.height - height; name: "fingerprint"; size: 128; color: root.fp.warn ? BarStyle.danger : BarStyle.accent }
                }
            }
            Column {
                width: body.width - 176 - 28; spacing: 6
                anchors.verticalCenter: parent.verticalCenter
                BarText {
                    font.pixelSize: 20; font.weight: Font.Bold
                    text: root.fp.reader === "" ? "Looking for the reader" : root.fp.reader === "missing" ? "fprintd is not installed" : root.fp.reader === "none" ? "No fingerprint reader"
                        : root.fp.phase === "touch" ? root.fp.passed + " of " + root.fp.stages : root.fp.phase === "saved" || root.fp.phase === "test" ? "Saved" : root.fp.phase === "done" ? "All set"
                        : root.fp.phase === "failed" ? "That did not work" : root.fp.fingers.length > 0 ? "Fingerprint is on" : "Unlock with your finger"
                }
                BarText {
                    width: parent.width; wrapMode: Text.Wrap; color: root.fp.warn ? BarStyle.danger : BarStyle.subtext
                    text: root.fp.reader === "missing" ? "Run install.sh --update to get it." : root.fp.reader === "none" ? "If this laptop has one, it may be busy or switched off in the BIOS."
                        : root.shown ? root.fp.message : root.fp.fingers.length > 0 ? "Touch the reader on the lock screen. Your password always works too." : "It takes about " + root.fp.stages + " touches. Your password keeps working too."
                }
                // one mark for every touch
                Row {
                    visible: root.fp.phase === "touch"; spacing: 5; topPadding: 8; bottomPadding: 4
                    Repeater {
                        model: root.fp.stages
                        delegate: Rectangle { required property int index; width: 22; height: 5; radius: 2.5; color: index < root.fp.passed ? BarStyle.accent : BarStyle.cardHigh; Behavior on color { ColorAnimation { duration: 200 } } }
                    }
                }
                Item { width: 1; height: 6 }
                Row {
                    spacing: 8
                    Go { visible: root.ready && !root.fp.busy && root.fp.phase !== "saved" && !root.choosing; tone: "filled"; label: root.fp.phase === "failed" ? "Try again" : root.fp.phase === "done" ? "Done" : "Add a finger"
                        onTapped: {
                            if (root.fp.phase === "done") root.fp.cancel()
                            else if (root.fp.phase === "failed") { const f = root.fp.finger; if (root.fp.fingers.includes(f)) root.fp.test(f); else root.fp.enroll(f) }
                            else root.choosing = true
                        } }
                    Go { visible: root.fp.busy || root.fp.phase === "failed" || root.choosing; label: "Cancel"; onTapped: { root.choosing = false; root.fp.cancel() } }
                    Go { visible: root.fp.reader === "none"; label: "Look again"; onTapped: root.fp.refresh() }
                }
            }
        }

        // which finger
        Column {
            visible: root.choosing && root.ready; width: parent.width; spacing: 10
            BarText { text: "Which finger?"; font.weight: Font.DemiBold }
            Repeater {
                model: ["right", "left"]
                delegate: Row {
                    id: hand
                    required property string modelData
                    spacing: 6
                    BarText { width: 48; anchors.verticalCenter: parent.verticalCenter; text: hand.modelData === "right" ? "Right" : "Left"; color: BarStyle.subtext }
                    Repeater {
                        model: root.fp.all.filter(f => f.startsWith(hand.modelData))
                        delegate: BarButton {
                            id: pick
                            required property string modelData
                            readonly property bool have: root.fp.fingers.includes(modelData)
                            readonly property string word: modelData.replace(/^(right|left)-/, "").replace("-finger", "")
                            enabled: !have; opacity: have ? 0.4 : 1
                            tone: "tonal"; width: pickText.implicitWidth + 26; height: 34
                            Rectangle { anchors.fill: parent; radius: pick.radius; color: pick.hovered ? BarStyle.border : BarStyle.cardHigh }
                            BarText { id: pickText; anchors.centerIn: parent; text: pick.word.charAt(0).toUpperCase() + pick.word.slice(1); color: pick.ink }
                            onTapped: { root.choosing = false; root.fp.enroll(pick.modelData) }
                        }
                    }
                }
            }
        }

        // the saved ones
        Column {
            visible: root.fp.fingers.length > 0; width: parent.width; spacing: 6
            Repeater {
                model: root.fp.fingers
                delegate: Rectangle {
                    id: saved
                    required property string modelData
                    width: body.width; height: 46; radius: BarStyle.radiusSmall; color: BarStyle.surface
                    BarIcon { x: 14; anchors.verticalCenter: parent.verticalCenter; name: "fingerprint"; size: 20; color: BarStyle.accent }
                    BarText { x: 46; anchors.verticalCenter: parent.verticalCenter; text: root.fp.label(saved.modelData) }
                    Row {
                        anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                        spacing: 4; opacity: root.fp.busy ? 0.4 : 1; enabled: !root.fp.busy
                        PanelButton { tone: "plain"; size: 32; icon: "touch_app"; tip: "Test it"; onTapped: { root.choosing = false; root.fp.test(saved.modelData) } }
                        PanelButton { tone: "plain"; size: 32; icon: "delete"; tip: "Remove"; onTapped: root.fp.remove(saved.modelData) }
                    }
                }
            }
        }
    }
}
