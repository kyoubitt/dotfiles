import QtQuick
import qs.services

// Settings > Fingerprint: a glass lens that fills as a finger is saved. fprintd wants a name for every finger; the page
// takes the next free one by itself, and calls them Finger 1, 2, 3.
Item {
    id: root
    readonly property var fp: Fingerprint
    readonly property bool ready: fp.reader === "ready"
    readonly property bool shown: fp.phase !== "idle"
    readonly property string next: fp.all.find(f => !fp.fingers.includes(f)) ?? ""
    implicitHeight: body.height

    Component.onCompleted: fp.refresh()
    Component.onDestruction: if (fp.busy || fp.phase !== "idle") fp.cancel()

    component Go: BarButton {
        id: go
        property string label: ""
        width: goText.implicitWidth + 32; height: 34; radius: 17
        BarText { id: goText; anchors.centerIn: parent; text: go.label; color: go.ink; font.weight: Font.DemiBold }
    }

    Column {
        id: body
        width: parent.width; spacing: 18; topPadding: 8; bottomPadding: 4

        Row {
            spacing: 28
            FingerLens {
                id: lens
                width: 184
                readonly property bool saving: root.fp.phase === "touch" || root.fp.phase === "saved"
                stages: saving ? root.fp.stages : 0
                passed: root.fp.passed
                level: saving ? root.fp.passed / root.fp.stages : root.fp.phase === "test" || root.fp.phase === "done" ? 1 : 0
                mood: !root.ready && root.fp.reader !== "" ? "off" : root.fp.phase === "failed" ? "miss" : root.fp.phase === "done" ? "ok" : root.fp.busy ? "touch" : "ready"
                // a touch that was not clear, while saving goes on
                Connections { target: root.fp; function onMessageChanged() { if (root.fp.busy && root.fp.warn) lens.shake() } }
            }
            Column {
                width: body.width - 184 - 28; spacing: 6
                anchors.verticalCenter: parent.verticalCenter
                BarText {
                    font.pixelSize: BarStyle.px(20); font.weight: Font.Bold
                    text: root.fp.reader === "" ? "Looking for the reader" : root.fp.reader === "missing" ? "fprintd is not installed" : root.fp.reader === "none" ? "No fingerprint reader"
                        : root.fp.phase === "touch" ? root.fp.passed + " of " + root.fp.stages : root.fp.phase === "saved" || root.fp.phase === "test" ? "Saved" : root.fp.phase === "done" ? "All set"
                        : root.fp.phase === "failed" ? "That did not work" : root.fp.fingers.length > 0 ? "Fingerprint is on" : "Unlock with your finger"
                }
                BarText {
                    width: parent.width; wrapMode: Text.Wrap; color: root.fp.warn ? BarStyle.danger : BarStyle.subtext
                    text: root.fp.reader === "missing" ? "Run install.sh --update to get it." : root.fp.reader === "none" ? "If this laptop has one, it may be busy or switched off in the BIOS."
                        : root.shown ? root.fp.message : root.fp.fingers.length > 0 ? "Touch the reader on the lock screen. Your password always works too." : "Touch the reader about " + root.fp.stages + " times. Your password keeps working."
                }
                Item { width: 1; height: 6 }
                Row {
                    spacing: 8
                    Go { visible: root.ready && root.fp.phase === "idle" && root.next !== ""; tone: root.fp.fingers.length > 0 ? "tonal" : "filled"; label: root.fp.fingers.length > 0 ? "Add another finger" : "Add a finger"; onTapped: root.fp.enroll(root.next) }
                    Go { visible: root.fp.phase === "failed" || root.fp.phase === "done"; tone: "filled"; label: root.fp.phase === "done" ? "Done" : "Try again"
                        onTapped: {
                            if (root.fp.phase === "done") { root.fp.cancel(); return }
                            const f = root.fp.finger
                            if (root.fp.fingers.includes(f)) root.fp.test(f); else root.fp.enroll(f)
                        } }
                    Go { visible: root.fp.busy || root.fp.phase === "failed"; label: "Cancel"; onTapped: root.fp.cancel() }
                    Go { visible: root.fp.reader === "none"; label: "Look again"; onTapped: root.fp.refresh() }
                }
            }
        }

        // what is saved
        Flow {
            visible: root.ready && root.fp.fingers.length > 0; width: parent.width; spacing: 8
            Repeater {
                model: root.fp.fingers
                delegate: Rectangle {
                    id: chip
                    required property string modelData
                    required property int index
                    readonly property bool busy: root.fp.busy && root.fp.finger === modelData
                    width: line.width + 24; height: 44; radius: 22
                    color: busy ? BarStyle.accentContainer : BarStyle.card
                    Behavior on color { ColorAnimation { duration: BarStyle.motionNormal } }
                    Row {
                        id: line
                        x: 16; anchors.verticalCenter: parent.verticalCenter; spacing: 6
                        BarIcon { anchors.verticalCenter: parent.verticalCenter; name: "fingerprint"; size: 20; color: BarStyle.accent }
                        BarText { anchors.verticalCenter: parent.verticalCenter; text: "Finger " + (chip.index + 1); rightPadding: 6 }
                        PanelButton { tone: "plain"; size: 32; radius: 16; icon: "touch_app"; tip: "Test"; enabled: !root.fp.busy; opacity: enabled ? 1 : 0.4; onTapped: root.fp.test(chip.modelData) }
                        PanelButton { tone: "plain"; size: 32; radius: 16; icon: "delete"; tip: "Remove"; enabled: !root.fp.busy; opacity: enabled ? 1 : 0.4; onTapped: root.fp.remove(chip.modelData) }
                    }
                }
            }
        }
    }
}
