import QtQuick
// What comes on top: the password, closing, the log, the extra apps, and what went wrong
Item {
    id: root
    required property Item stage
    required property Item frame
    readonly property string open: App.sheet !== "" ? App.sheet : App.error && App.page !== "review" ? "problem" : ""
    Rectangle { anchors.fill: parent; color: Look.dim; opacity: root.open !== "" ? 0.6 : 0; visible: opacity > 0; Behavior on opacity { NumberAnimation { duration: Look.ms } } MouseArea { enabled: root.open !== ""; anchors.fill: parent; hoverEnabled: true; onWheel: e => e.accepted = true } }

    component Sheet: FocusScope {
        id: sh
        property string name
        property Item first: null
        readonly property bool on: root.open === name
        default property alias inside: body.data
        parent: root.frame; z: 20; x: (1280 - width) / 2; y: (720 - height) / 2; width: 520; height: 300
        opacity: on ? 1 : 0; visible: on || opacity > 0; enabled: on
        Behavior on opacity { NumberAnimation { duration: Look.ms; easing.type: Easing.OutCubic } }
        onOnChanged: if (on) Qt.callLater(() => { if (sh.first) sh.first.forceActiveFocus() })
        Glass { stage: root.stage; anchors.fill: parent; solid: true; path: sheet(width, height, 24) }
        Item { id: body; anchors.fill: parent; anchors.margins: 32 }
    }

    Sheet {
        id: pass; name: "password"; height: 306; first: field
        readonly property int wrong: App.password.wrong ?? 0
        onOnChanged: { field.text = ""; eye.open = false }
        function send(): void { if (field.text === "") return; const s = field.text; field.text = ""; App.send(s) }
        T { text: "Your password"; font.pixelSize: 24; font.weight: 700 }
        T { y: 38; width: parent.width; wrapMode: Text.WordWrap; font.pixelSize: 15; color: pass.wrong > 0 || App.password.again ? Look.bad : Look.sub
            text: pass.wrong >= 2 ? "That was wrong twice. A third time locks your account for ten minutes." : App.password.again ? "That was not right. Try once more." : "For packages and the login screen. It goes straight to sudo and is not kept." }
        Rectangle {
            y: 98; width: parent.width; height: 50; radius: 14; color: Qt.alpha(Look.text, 0.08); border.width: field.activeFocus ? 2 : 0; border.color: Look.accent
            TextInput { id: field; anchors.fill: parent; anchors.leftMargin: 16; anchors.rightMargin: 56; verticalAlignment: Text.AlignVCenter; clip: true; color: Look.text; selectionColor: Look.accent; font.family: Look.font; font.pixelSize: 18; echoMode: eye.open ? TextInput.Normal : TextInput.Password
                inputMethodHints: Qt.ImhHiddenText | Qt.ImhSensitiveData | Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase; activeFocusOnTab: true; Accessible.name: "Password"; onAccepted: pass.send(); Keys.onEscapePressed: App.cancelPassword() }
            Tap { id: eye; property bool open: false; anchors.right: parent.right; width: 50; height: 50; Accessible.name: "Show the password"; onAct: open = !open; I { anchors.centerIn: parent; name: eye.open ? "visibility_off" : "visibility"; color: Look.sub } }
        }
        Row { anchors.right: parent.right; anchors.bottom: parent.bottom; spacing: 12; Btn { label: "Cancel"; onAct: App.cancelPassword() } Btn { label: "Continue"; main: true; enabled: field.text !== ""; onAct: pass.send() } }
    }

    Sheet {
        name: "close"; first: stay; height: 252
        T { text: "Stop installing?"; font.pixelSize: 24; font.weight: 700 }
        T { y: 42; width: parent.width; wrapMode: Text.WordWrap; lineHeight: 1.3; font.pixelSize: 15; color: Look.sub; text: "The package that is going in now is finished first, so nothing is left half done. Open the installer again to carry on from there." }
        Row { anchors.right: parent.right; anchors.bottom: parent.bottom; spacing: 12; Btn { label: "Stop and close"; onAct: { App.leaving = true; App.stopIt() } } Btn { id: stay; label: "Keep installing"; main: true; onAct: App.sheet = "" } }
    }

    Sheet {
        name: "problem"; first: retry; width: 600; height: 330
        T { text: "It can't go on yet"; font.pixelSize: 24; font.weight: 700; width: parent.width; elide: Text.ElideRight }
        T { y: 42; width: parent.width; height: 150; wrapMode: Text.WordWrap; elide: Text.ElideRight; lineHeight: 1.3; font.pixelSize: 15; color: Look.sub; text: (App.error?.text ?? "") + "\n\nWhat went in so far stays, and your configs are safe. The desktop needs this part, so it can't be skipped." }
        Row { anchors.bottom: parent.bottom; anchors.right: parent.right; spacing: 12
            Btn { label: "Stop"; onAct: { App.error = null; App.leaving = false; App.stopIt() } } Btn { label: "Open log"; icon: "article"; onAct: App.sheet = "details" } Btn { id: retry; label: "Try again"; icon: "refresh"; main: true; onAct: App.retry() } }
    }

    Sheet {
        name: "details"; width: 1000; height: 600; first: hide
        T { text: "Details"; font.pixelSize: 24; font.weight: 700 }
        T { anchors.right: parent.right; y: 10; text: App.log.replace(App.home, "~"); font.pixelSize: 13; color: Look.sub }
        ListView {
            id: log; property bool follow: true; y: 48; width: parent.width; height: parent.height - 48 - 62; clip: true; model: App.lines; boundsBehavior: Flickable.StopAtBounds
            onCountChanged: if (follow) Qt.callLater(positionViewAtEnd)
            onMovementEnded: follow = atYEnd
            delegate: Text { required property string line; width: log.width; wrapMode: Text.WrapAnywhere; text: line; textFormat: Text.PlainText; color: Look.sub; font.family: "monospace"; font.pixelSize: 13 }
        }
        Btn { id: hide; anchors.right: parent.right; anchors.bottom: parent.bottom; label: "Hide"; main: true; onAct: App.sheet = ""
            Keys.onUpPressed: { log.follow = false; log.flick(0, 1200) } Keys.onDownPressed: log.flick(0, -1200) }
    }

    Sheet {
        id: extra; name: "packages"; width: 900; height: 620; first: ok
        readonly property var rows: { const out = []; let g = ""; for (const p of App.extras) { if (p.group !== g) { g = p.group; out.push({ head: g }) } out.push(p) } return out }
        T { text: "Extra apps"; font.pixelSize: 24; font.weight: 700 }
        T { y: 36; text: "Next to each one is what you would miss without it."; color: Look.sub }
        ListView {
            id: rows; y: 70; width: parent.width; height: parent.height - 70 - 62; clip: true; model: extra.rows; boundsBehavior: Flickable.StopAtBounds; cacheBuffer: 4000; reuseItems: false
            delegate: Loader { required property var modelData; width: rows.width - 14; sourceComponent: modelData.head ? head : one
                Component { id: head; T { topPadding: 18; bottomPadding: 6; text: modelData.head; font.pixelSize: 16; font.weight: 600; color: Look.lit } }
                Component { id: one; Tap {
                    readonly property bool on: !App.off[modelData.name] || !modelData.missing
                    height: 44; r: 10; enabled: modelData.missing; Accessible.role: Accessible.CheckBox; Accessible.name: modelData.name; Accessible.checked: on; onAct: App.toggle([modelData.name], !on)
                    onActiveFocusChanged: if (activeFocus) { const y = mapToItem(rows.contentItem, 0, 0).y; if (y < rows.contentY) rows.contentY = y; else if (y + 48 > rows.contentY + rows.height) rows.contentY = y + 48 - rows.height }
                    Rectangle { x: 6; width: 22; height: 22; radius: 7; anchors.verticalCenter: parent.verticalCenter; color: parent.on ? Qt.alpha(Look.accent, parent.enabled ? 1 : 0.5) : "transparent"; border.width: parent.on ? 0 : 2; border.color: Qt.alpha(Look.text, 0.45); I { visible: parent.parent.on; anchors.centerIn: parent; name: "check"; font.pixelSize: 18; color: Look.ink } }
                    T { x: 44; width: 280; elide: Text.ElideRight; anchors.verticalCenter: parent.verticalCenter; text: modelData.name; font.weight: 500 }
                    T { x: 336; width: parent.width - 336; elide: Text.ElideRight; anchors.verticalCenter: parent.verticalCenter; text: parent.enabled ? modelData.for : modelData.for + " (already there)"; color: Look.sub } } }
            }
            Rectangle { parent: rows; anchors.right: parent.right; width: 3; radius: 1.5; color: Qt.alpha(Look.text, 0.3); y: rows.visibleArea.yPosition * rows.height; height: rows.visibleArea.heightRatio * rows.height }
        }
        Row { anchors.bottom: parent.bottom; spacing: 12; Btn { label: "All"; onAct: App.off = {} } Btn { label: "None"; onAct: App.toggle(App.extras.map(p => p.name), false) } }
        Btn { id: ok; anchors.right: parent.right; anchors.bottom: parent.bottom; label: "Done"; main: true; onAct: App.sheet = "" }
    }

    // An extra that didn't work doesn't stop the rest, so this only sits in the corner
    Column {
        parent: root.frame; z: 10; anchors.horizontalCenter: parent.horizontalCenter; y: 640 - height - 16; spacing: 8
        visible: App.page === "eclipse" && App.running && App.sheet === "" && !App.error && !App.stopping
        Repeater {
            model: App.warnings.filter(w => !w.again).slice(-1)
            Item {
                id: w; required property var modelData; width: 860; height: 64
                Glass { stage: root.stage; anchors.fill: parent; solid: true; path: sheet(860, 64, 18) }
                I { x: 20; anchors.verticalCenter: parent.verticalCenter; name: "warning"; color: Look.bad }
                T { x: 54; width: 420; anchors.verticalCenter: parent.verticalCenter; wrapMode: Text.WordWrap; maximumLineCount: 2; elide: Text.ElideRight; text: w.modelData.text }
                Row { anchors.right: parent.right; anchors.rightMargin: 9; anchors.verticalCenter: parent.verticalCenter; spacing: 6; Link { label: "Open log"; onAct: App.sheet = "details" } Link { label: "Skip"; onAct: App.skip(w.modelData.step) } Btn { visible: App.optional(w.modelData.step); label: "Try again"; onAct: App.again(w.modelData.step) } }
            }
        }
    }
}
