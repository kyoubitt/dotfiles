pragma ComponentBehavior: Bound

import QtQuick
import Quickshell

// Wi-Fi and Bluetooth: one big glass bubble in the middle, what can be joined circling round it. The bubble is what is
// connected; hold it to let go. A press on a pill joins, and the bubble asks for the password when there is one.
// The two panels (WifiPanel, BluetoothPanel) say what the pills are and what happens.
Item {
    id: root
    readonly property real contentWidth: 620
    readonly property real contentHeight: 452

    property string title
    property bool present: true            // there is an adapter
    property bool on: false
    property string icon                   // of the thing itself
    property string iconOff
    property string empty                  // said in the bubble while nothing is connected
    // [{ key, icon, name, note, on, known, busy, failed }]
    property var pills: []
    property var joined: null              // { name, icon, note } in the bubble
    property string busy: ""               // the name being joined
    property string asking: ""             // key of the network that wants a password
    property string askNote: ""
    property string picked: ""             // key of a known pill opened with a right click or a long press
    readonly property bool searching: present && on && !joined && asking === "" && picked === ""
    signal power()
    signal press(string key)
    signal secret(string key, string text)
    signal cancel()
    signal leave()
    signal forget(string key)

    // eight fit round the bubble; the rest are a page further
    readonly property int most: 8
    property int page: 0
    readonly property int pages: Math.max(1, Math.ceil(pills.length / most))
    onPagesChanged: page = Math.min(page, pages - 1)
    readonly property var seen: pills.slice(page * most, page * most + most)
    readonly property var chosen: pills.find(p => p.key === picked) ?? null

    // they sway a little, never far enough to lose the one you are aiming at
    property real sway: 0
    SequentialAnimation on sway {
        running: root.on && BarStyle.motion !== "off" && !stage.busy
        loops: Animation.Infinite
        NumberAnimation { to: 0.05; duration: 5200; easing.type: Easing.InOutSine }
        NumberAnimation { to: -0.05; duration: 5200; easing.type: Easing.InOutSine }
    }

    BarText { x: 22; y: 18; text: root.title; font.pixelSize: BarStyle.px(21); font.weight: Font.Bold }
    BarSwitch { visible: root.present; anchors { right: parent.right; rightMargin: 20 } y: 15; checked: root.on; onToggled: root.power() }

    Item {
        id: stage
        readonly property bool busy: root.asking !== "" || root.picked !== "" || over.hovered
        x: 0; y: 52; width: parent.width; height: parent.height - y - 8
        readonly property real cx: width / 2
        readonly property real cy: height / 2 - 2
        HoverHandler { id: over }
        WheelHandler {
            enabled: root.pages > 1
            property real gone: 0
            onWheel: e => { gone += e.angleDelta.y; if (Math.abs(gone) >= 120) { root.page = (root.page + (gone < 0 ? 1 : root.pages - 1)) % root.pages; gone = 0 } }
        }
        ShaderEffect {
            id: radar
            // the light's way round; a device shows itself when it comes past
            readonly property bool on: root.searching && BarStyle.pace > 0
            readonly property bool seenOn: on || opacity > 0.01
            anchors.centerIn: ball; width: parent.width; height: 2 * Math.min(parent.cy + 52, parent.height - parent.cy + 8)
            visible: seenOn; opacity: on ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: BarStyle.motionSlow } }
            property color tone: BarStyle.accent
            property vector2d size: Qt.vector2d(width, height)
            property real ball: 86
            property real sweep: 0
            property real wave: 0
            NumberAnimation on sweep { running: radar.on; from: -Math.PI / 2; to: 1.5 * Math.PI; duration: 3000; loops: Animation.Infinite }
            NumberAnimation on wave { running: radar.on; from: 0; to: 1; duration: 5400; loops: Animation.Infinite }
            fragmentShader: Qt.resolvedUrl("shaders/radar.frag.qsb")
        }

        Repeater {
            model: ScriptModel { values: root.on ? root.seen : []; objectProp: "key" }
            delegate: Item {
                id: pill
                required property var modelData
                required property int index
                readonly property real angle: -Math.PI / 2 + Math.PI / Math.max(2, root.seen.length) + index / Math.max(1, root.seen.length) * 2 * Math.PI + root.sway
                property real spread: 0
                // how long ago the radar's light was on it, in radians
                readonly property real passed: radar.on ? (((radar.sweep - angle) % 6.2832) + 6.2832) % 6.2832 : 0
                property bool met: false
                onPassedChanged: if (!met && (!radar.on || passed < 0.4)) met = true
                Component.onCompleted: if (!radar.on || passed < 0.4) met = true
                Connections { target: radar; function onOnChanged(): void { if (!radar.on) pill.met = true } }
                onMetChanged: if (met) spread = 1
                readonly property real wide: { const c = Math.cos(angle); return Math.sign(c) * Math.pow(Math.abs(c), 0.75) }        // the upper and lower ones move apart
                Behavior on spread { NumberAnimation { duration: BarStyle.ms(420); easing.type: Easing.OutBack; easing.overshoot: 0.8 } }
                readonly property bool dim: root.asking !== "" && root.asking !== modelData.key || root.picked !== "" && root.picked !== modelData.key
                width: 180; height: 48
                x: Math.max(8, Math.min(stage.width - width - 8, stage.cx + wide * 214 * spread - width / 2))
                y: Math.max(2, Math.min(stage.height - height - 2, stage.cy + Math.sin(angle) * 148 * spread - height / 2))
                opacity: Math.min(1, spread) * (dim ? 0.35 : 1)
                Behavior on opacity { NumberAnimation { duration: BarStyle.motionNormal } }
                scale: ma.pressed ? 0.96 : hv.hovered ? 1.04 : 1
                Behavior on scale { NumberAnimation { duration: BarStyle.motionNormal; easing.type: Easing.OutCubic } }
                Rectangle {
                    anchors.fill: parent; radius: height / 2
                    color: pill.modelData.failed ? Qt.alpha(BarStyle.danger, 0.22) : pill.modelData.busy ? BarStyle.accentContainer : hv.hovered ? BarStyle.cardHigh : BarStyle.card
                    Behavior on color { ColorAnimation { duration: BarStyle.motionNormal } }
                }
                Rectangle { anchors.fill: parent; radius: height / 2; visible: radar.on; color: BarStyle.accent; opacity: 0.5 * Math.pow(Math.max(0, 1 - pill.passed / 1.6), 2) }
                Rectangle {
                    x: 7; anchors.verticalCenter: parent.verticalCenter; width: 34; height: 34; radius: 17
                    color: pill.modelData.known ? BarStyle.accentContainer : BarStyle.card
                    BarIcon { anchors.centerIn: parent; name: pill.modelData.icon; size: 18; color: pill.modelData.known ? BarStyle.accent : BarStyle.text }
                }
                Column {
                    x: 48; width: parent.width - x - 14; anchors.verticalCenter: parent.verticalCenter
                    BarText { width: parent.width; elide: Text.ElideRight; text: pill.modelData.name; font.weight: Font.DemiBold }
                    BarText { width: parent.width; elide: Text.ElideRight; visible: text !== ""; text: pill.modelData.note; font.pixelSize: BarStyle.px(12); color: pill.modelData.failed ? BarStyle.danger : BarStyle.subtext }
                }
                HoverHandler { id: hv; cursorShape: Qt.PointingHandCursor }
                MouseArea {
                    id: ma
                    anchors.fill: parent; acceptedButtons: Qt.LeftButton | Qt.RightButton
                    onClicked: m => { if (m.button === Qt.RightButton) root.pick(pill.modelData); else { root.picked = ""; root.press(pill.modelData.key) } }
                    onPressAndHold: root.pick(pill.modelData)
                }
                BarTip { text: pill.modelData.name; external: hv.hovered && pill.modelData.name.length > 15 }
            }
        }

        // ---- the bubble
        Item {
            id: ball
            readonly property bool wide: root.asking !== "" || root.chosen !== null
            width: wide ? 214 : 172; height: width
            Behavior on width { NumberAnimation { duration: BarStyle.ms(260); easing.type: BarStyle.settle; easing.overshoot: 0.8 } }
            x: stage.cx - width / 2; y: stage.cy - height / 2
            readonly property bool lit: root.on && !!root.joined && !wide
            Rectangle {
                anchors.fill: parent; radius: width / 2
                color: ball.lit ? Qt.alpha(BarStyle.accent, 0.36) : BarStyle.cardHigh
                Behavior on color { ColorAnimation { duration: BarStyle.motionSlow } }
            }
            Tank { anchors.fill: parent; level: hold.level; stirred: hold.level > 0; tone: BarStyle.danger; visible: hold.level > 0.001 }

            // hold to disconnect; a press while it is off turns it on
            Item {
                id: hold
                property real level: 0
                property bool fired: false
                anchors.fill: parent; enabled: !ball.wide
                NumberAnimation { id: fill; target: hold; property: "level"; to: 1; duration: 650 * (1 - hold.level) + 1; onFinished: if (hold.level >= 1 && !hold.fired) { hold.fired = true; root.leave(); drain.restart() } }
                NumberAnimation { id: drain; target: hold; property: "level"; to: 0; duration: BarStyle.ms(280); easing.type: Easing.OutCubic }
                HoverHandler { id: bh; cursorShape: ball.lit || !root.on ? Qt.PointingHandCursor : Qt.ArrowCursor }
                MouseArea {
                    anchors.fill: parent
                    onPressed: if (ball.lit) { hold.fired = false; drain.stop(); fill.restart() }
                    onReleased: { fill.stop(); if (!hold.fired) drain.restart() }
                    onCanceled: { fill.stop(); drain.restart() }
                    onClicked: if (!root.on && root.present) root.power()
                }
            }
            Column {
                visible: !ball.wide
                anchors.centerIn: parent; width: parent.width - 34; spacing: 3
                BarIcon {
                    anchors.horizontalCenter: parent.horizontalCenter; size: 44; fill: 1
                    name: !root.on ? root.iconOff : root.joined ? root.joined.icon : root.icon
                    color: root.on ? BarStyle.text : BarStyle.faint
                    // breathes while it is joining
                    SequentialAnimation on opacity {
                        running: root.on && root.busy !== "" && BarStyle.pace > 0; loops: Animation.Infinite
                        onRunningChanged: if (!running) parent.opacity = 1
                        NumberAnimation { to: 0.45; duration: 1100; easing.type: Easing.InOutSine }
                        NumberAnimation { to: 1; duration: 1100; easing.type: Easing.InOutSine }
                    }
                }
                BarText { width: parent.width; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight; font.pixelSize: BarStyle.px(17); font.weight: Font.Bold
                    text: !root.present ? "No adapter" : !root.on ? "Off" : root.busy !== "" ? root.busy : root.joined ? root.joined.name : root.empty }
                BarText { width: parent.width; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight; font.pixelSize: BarStyle.px(13); color: BarStyle.subtext; visible: text !== ""
                    text: !root.present ? "" : !root.on ? "Press to turn on" : root.busy !== "" ? "Connecting" : !root.joined ? "" : hold.level > 0.02 ? "Hold to disconnect" : bh.hovered ? "Hold to disconnect" : root.joined.note }
            }

            // the password, for exactly the network that was pressed
            Column {
                visible: root.asking !== ""
                anchors.centerIn: parent; width: 172; spacing: 9
                BarIcon { anchors.horizontalCenter: parent.horizontalCenter; name: "lock"; size: 24; fill: 1; color: BarStyle.accent }
                BarText { width: parent.width; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight; text: root.pills.find(p => p.key === root.asking)?.name ?? root.asking; font.weight: Font.Bold }
                Rectangle {
                    width: parent.width; height: 36; radius: 18; color: BarStyle.card
                    TextInput {
                        id: field
                        readonly property string target: root.asking
                        enabled: target !== ""
                        onTargetChanged: { text = ""; eye.open = false; if (target !== "") forceActiveFocus(); else focus = false }
                        anchors { fill: parent; leftMargin: 14; rightMargin: 34 }
                        verticalAlignment: TextInput.AlignVCenter; clip: true; color: BarStyle.text; selectionColor: BarStyle.accent
                        font.family: hint.font.family; font.pixelSize: hint.font.pixelSize
                        echoMode: eye.open ? TextInput.Normal : TextInput.Password
                        onAccepted: if (text.length >= 8) { const k = target, t = text; text = ""; root.secret(k, t) }
                        BarText { id: hint; visible: field.text === ""; anchors.verticalCenter: parent.verticalCenter; text: "Password"; color: BarStyle.faint }
                    }
                    BarIcon {
                        id: eye
                        property bool open: false
                        anchors { right: parent.right; rightMargin: 11; verticalCenter: parent.verticalCenter } name: open ? "visibility_off" : "visibility"; size: 17; color: BarStyle.subtext
                        MouseArea { anchors { fill: parent; margins: -8 } cursorShape: Qt.PointingHandCursor; onClicked: eye.open = !eye.open }
                    }
                }
                BarText { visible: root.askNote !== ""; width: parent.width; horizontalAlignment: Text.AlignHCenter; text: root.askNote; font.pixelSize: BarStyle.px(11); color: BarStyle.danger }
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter; spacing: 8
                    PanelButton { size: 34; radius: 17; tone: "plain"; icon: "close"; onTapped: root.cancel() }
                    PanelButton { size: 34; radius: 17; tone: "filled"; icon: "arrow_forward"; opacity: field.text.length >= 8 ? 1 : 0.45; onTapped: field.accepted() }
                }
            }
            // a known one, asked to be forgotten
            Column {
                visible: root.asking === "" && root.chosen !== null
                anchors.centerIn: parent; width: 172; spacing: 10
                BarText { width: parent.width; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight; text: root.chosen?.name ?? ""; font.weight: Font.Bold; font.pixelSize: BarStyle.px(15) }
                BarText { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: "Forget it?"; color: BarStyle.subtext }
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter; spacing: 8
                    PanelButton { size: 38; radius: 19; icon: "close"; onTapped: root.picked = "" }
                    PanelButton { size: 38; radius: 19; tone: "filled"; accentColor: BarStyle.danger; icon: "delete"; onTapped: { const k = root.picked; root.picked = ""; root.forget(k) } }
                }
            }
        }

        // the pages
        Row {
            visible: root.on && root.pages > 1
            anchors { right: parent.right; rightMargin: 16; bottom: parent.bottom; bottomMargin: 6 } spacing: 5
            Repeater {
                model: root.pages
                Rectangle {
                    id: pip
                    required property int index
                    width: index === root.page ? 18 : 8; height: 8; radius: 4; color: index === root.page ? BarStyle.text : BarStyle.faint
                    Behavior on width { NumberAnimation { duration: BarStyle.motionNormal } }
                    MouseArea { anchors { fill: parent; margins: -8 } cursorShape: Qt.PointingHandCursor; onClicked: root.page = pip.index }
                }
            }
        }
    }
    function pick(p: var): void { if (p.known) { root.cancel(); root.picked = p.key } }
    // Escape: out of the question first, then the panel closes
    function back(): bool { if (asking !== "") { cancel(); return true } if (picked !== "") { picked = ""; return true } return false }
}
