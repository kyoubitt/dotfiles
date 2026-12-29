import QtQuick
import QtQuick.Effects

// Umbra's login screen. It opens on the very picture the boot screen ends with (plymouth/umbra); then the wallpaper
// sharpens, the eclipse rises a little and whoever logs in appears in it. Its ring turns while the password is checked, goes
// red when it is wrong and opens over the whole screen when it is right. The large digits, the wave in the power buttons and
// the small jump of the field are ideas from ilyamiro's login screen (serpantinum).
// It stands alone (SDDM runs it as its own user): colours and picture come from theme.conf, which
// scripts/theme-sync.sh rewrites with every wallpaper.
Rectangle {
    id: root
    width: Screen.width; height: Screen.height
    color: conf("BackgroundColor", "#101010")

    readonly property real s: Math.max(0.6, height / 1080)
    readonly property color accent: conf("HighlightBackgroundColor", "#ffa620")
    readonly property color inkOnAccent: conf("HighlightTextColor", "#101010")
    readonly property color accentSoft: Qt.tint(accent, Qt.rgba(1, 1, 1, 0.25))
    readonly property color danger: "#ff8a80"
    readonly property color card: Qt.alpha(Qt.tint(Qt.darker(conf("FormBackgroundColor", "#101010"), 1.6), Qt.alpha(accent, 0.085)), 0.94)      // the lock screen's panel
    readonly property color cardHigh: Qt.tint(card, Qt.rgba(1, 1, 1, 0.12))
    readonly property int round: Math.round(14 * s)
    readonly property string face: "Google Sans Flex"

    property int session: Math.max(0, sessionModel.lastIndex)
    property int user: Math.max(0, userModel.lastIndex)
    property bool failed: false
    property bool checking: false
    // (count is read first, so these follow when SDDM fills its lists)
    readonly property var person: users.count > user ? users.itemAt(user) : null
    readonly property var desktop: sessions.count > session ? sessions.itemAt(session) : null
    readonly property bool askName: users.count === 0      // SDDM lists nobody: the name has to be typed
    readonly property string login: askName ? nameField.text : (person?.login || userModel.lastUser)

    function conf(key: string, other: string): string { const v = config[key]; return v ? String(v) : other }
    function enter(): void {
        if (checking || login === "") return
        failed = false; checking = true; patience.restart()
        sddm.login(login, password.text, session)
    }

    component Label: Text {
        color: "white"; font.family: root.face; font.pixelSize: Math.round(14 * root.s); renderType: Text.NativeRendering
        style: Text.Raised; styleColor: Qt.rgba(0, 0, 0, 0.4)
    }
    component Icon: Text {
        font.family: "Material Symbols Rounded"; font.pixelSize: Math.round(22 * root.s); color: "white"; renderType: Text.NativeRendering
    }

    // what SDDM knows, readable by index
    Repeater { id: users; model: userModel; Item { required property var model; readonly property string login: model.name ?? ""; readonly property string shown: model.realName || model.name || ""; readonly property string icon: model.icon ?? "" } }
    Repeater { id: sessions; model: sessionModel; Item { required property var model; readonly property string shown: model.name ?? "" } }

    Connections {
        target: sddm
        function onLoginFailed(): void { root.checking = false; root.failed = true; password.text = ""; password.forceActiveFocus(); shake.restart(); flash.restart() }
        function onLoginSucceeded(): void { root.checking = false; leave.start() }
    }
    // never stay stuck on "checking" when no answer comes
    Timer { id: patience; interval: 15000; onTriggered: root.checking = false }
    NumberAnimation { id: leave; target: root; property: "leaving"; to: 1; duration: 340; easing.type: Easing.InCubic }
    property real leaving: 0
    // 0..1 each, one after the other
    property real light: 0
    property real open: 0
    SequentialAnimation {
        running: true
        PauseAnimation { duration: 350 }                 // the first frames of a cold start are slow
        NumberAnimation { target: root; property: "light"; to: 1; duration: 900; easing.type: Easing.InOutCubic }
        NumberAnimation { target: root; property: "open"; to: 1; duration: 320; easing.type: Easing.OutBack; easing.overshoot: 1.1 }
    }

    // ---------- the picture
    Item {
        id: picture
        anchors.fill: parent
        Image { id: paper; anchors.fill: parent; source: "file://" + root.conf("Background", ""); fillMode: Image.PreserveAspectCrop; asynchronous: false; sourceSize.height: root.height; visible: root.light >= 1 }
        MultiEffect { anchors.fill: parent; visible: root.light < 1; source: paper; autoPaddingEnabled: false; blurEnabled: true; blurMax: 64; blur: 1 - root.light }
        Rectangle { anchors.fill: parent; color: "black"; opacity: 0.22 + 0.38 * (1 - root.light) }
    }
    ShaderEffectSource { id: behind; anchors.fill: parent; sourceItem: picture; visible: false; smooth: true }
    MouseArea { anchors.fill: parent; onClicked: (root.askName ? nameField : password).forceActiveFocus() }

    // ---------- what the boot screen left on the screen. It may still be of an older wallpaper: this one shines through as it
    // sharpens, so the change is never seen. Without the boot screen the wallpaper starts out dark and soft by itself.
    component Shot: Image {
        property string name
        source: name !== "ring" && !eclipse.booted ? "" : "file://" + root.conf("BootPictures", "/usr/share/plymouth/themes/umbra") + "/" + name + ".png"; asynchronous: false; smooth: true
    }
    Shot { id: back; name: "back"; anchors.fill: parent; fillMode: Image.PreserveAspectCrop; opacity: 1 - Math.min(1, root.light * 1.5); visible: opacity > 0 }
    Item {
        id: eclipse
        readonly property bool booted: ring.status === Image.Ready
        readonly property real u: Math.min(1.5, root.height / 1080)
        readonly property real small: 150 * root.s / (216 * u)
        readonly property real restY: 470 * root.s
        property real push: 0
        width: 1; height: 1
        x: Math.round(root.width / 2) + push; y: Math.round(root.height / 2 + (restY - root.height / 2) * root.light)
        scale: (1 + (small - 1) * root.light) * (1 + 7 * root.leaving * root.leaving)
        opacity: 1 - Math.pow(root.leaving, 3)
        Item {
            scale: eclipse.u; opacity: 1 - Math.max(0, Math.min(1, root.light * 1.6 - 0.4)); visible: eclipse.booted && opacity > 0
            Repeater { model: 3; Shot { required property int index; name: "corona-" + index; anchors.centerIn: parent; opacity: 0.5 + 0.5 * Math.cos(1.1 - index * 2 * Math.PI / 3) } }
            Shot { name: "moon"; anchors.centerIn: parent }
            Shot { id: ring; name: "ring"; anchors.centerIn: parent }
            Shot { name: "star"; x: 216 * Math.SQRT1_2 - width / 2; y: -216 * Math.SQRT1_2 - height / 2 }
        }
        Eclipse {
            id: halo
            property real red: 0
            width: 540 * eclipse.u; anchors.centerIn: parent; dark: "#000000"; moon: 1 - root.leaving
            light: Qt.tint(root.accent, Qt.alpha(root.danger, red))
            opacity: eclipse.booted ? Math.max(0, root.light * 1.6 - 0.6) : 1
            // back to where it stood once the answer is there
            RotationAnimation on rotation { running: root.checking; from: 0; to: 360; duration: 1100; loops: Animation.Infinite }
            RotationAnimation { id: settle; target: halo; property: "rotation"; to: 0; duration: 240; direction: RotationAnimation.Shortest; easing.type: Easing.OutCubic }
            Connections { target: root; function onCheckingChanged(): void { if (!root.checking) settle.restart() } }
            SequentialAnimation {
                id: flash
                NumberAnimation { target: halo; property: "red"; to: 1; duration: 90 }
                PauseAnimation { duration: 900 }
                NumberAnimation { target: halo; property: "red"; to: 0; duration: 500 }
            }
        }
        SequentialAnimation {
            id: shake
            NumberAnimation { target: eclipse; property: "push"; to: -14; duration: 50 }
            NumberAnimation { target: eclipse; property: "push"; to: 11; duration: 60 }
            NumberAnimation { target: eclipse; property: "push"; to: -6; duration: 60 }
            NumberAnimation { target: eclipse; property: "push"; to: 0; duration: 70 }
        }
    }

    // ---------- who, in the eclipse like its moon
    Item {
        id: who
        width: Math.round(262 * root.s); height: width
        x: Math.round((root.width - width) / 2) + eclipse.push; y: Math.round(eclipse.restY - height / 2)
        opacity: Math.max(0, Math.min(1, root.open)) * (1 - Math.min(1, root.leaving * 2)); scale: 0.92 + 0.08 * root.open
        readonly property string picture: root.person?.icon ?? ""
        Label {
            anchors.centerIn: parent
            text: (root.login || "?").charAt(0).toUpperCase(); color: root.accent; style: Text.Normal
            font.pixelSize: Math.round(112 * root.s); font.weight: Font.DemiBold; visible: photo.status !== Image.Ready || !photo.own
        }
        Image {
            id: photo
            // SDDM's own grey stand-in is not a picture of anyone
            readonly property bool own: who.picture !== "" && !who.picture.includes("/.face.icon") && !who.picture.includes("/faces/")
            anchors.fill: parent; source: own ? who.picture : ""; fillMode: Image.PreserveAspectCrop; visible: false; sourceSize: Qt.size(512, 512); smooth: true; mipmap: true
            layer.enabled: true
        }
        Rectangle { id: disc; anchors.fill: parent; radius: width / 2; visible: false; layer.enabled: true; layer.smooth: true }
        MultiEffect { anchors.fill: parent; source: photo; maskEnabled: true; maskSource: disc; maskThresholdMin: 0.5; maskSpreadAtMin: 1; visible: photo.own && photo.status === Image.Ready }
        MouseArea { anchors.fill: parent; enabled: users.count > 1; cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor; onClicked: front.next() }
    }

    Item {
        id: front
        anchors.fill: parent
        opacity: Math.max(0, (root.light - 0.4) / 0.6) * (1 - Math.min(1, root.leaving * 1.6))
        function next(): void { root.user = (root.user + 1) % users.count; password.text = ""; root.failed = false; password.forceActiveFocus() }

        // ---------- date and clock
        Label {
            id: date
            x: Math.round((parent.width - width) / 2); y: Math.round(44 * root.s)
            font.pixelSize: Math.round(22 * root.s); font.weight: Font.DemiBold
        }
        GlassText {
            id: clock
            x: Math.round((parent.width - width) / 2); y: Math.round(48 * root.s)
            font.family: root.face; font.pixelSize: Math.round(220 * root.s); font.weight: Font.Bold; font.letterSpacing: -10 * root.s
            font.variableAxes: ({ "ROND": 100 })
            backdrop: behind
        }
        Timer {
            interval: 1000; running: true; repeat: true; triggeredOnStart: true
            onTriggered: { const now = new Date(); clock.text = Qt.formatTime(now, "hh:mm"); date.text = Qt.locale().toString(now, "dddd d MMMM") }
        }

        // ---------- name and password
        component Field: Rectangle {
            id: field
            property alias input: entry
            property alias text: entry.text
            property string hint: ""
            property bool secret: false
            signal accepted()
            width: Math.round(380 * root.s); height: Math.round(52 * root.s); radius: root.round
            color: entry.activeFocus ? root.cardHigh : root.card
            function forceActiveFocus(): void { entry.forceActiveFocus() }
            // a small jump when it is its turn
            SequentialAnimation {
                id: jump
                NumberAnimation { target: field; property: "scale"; to: 1.02; duration: 120; easing.type: Easing.OutQuad }
                NumberAnimation { target: field; property: "scale"; to: 1; duration: 250; easing.type: Easing.OutQuint }
            }
            TextInput {
                id: entry
                anchors.fill: parent; anchors.leftMargin: 56 * root.s; anchors.rightMargin: 56 * root.s
                verticalAlignment: TextInput.AlignVCenter; horizontalAlignment: TextInput.AlignHCenter; clip: true
                echoMode: field.secret ? TextInput.Password : TextInput.Normal; passwordCharacter: "●"
                color: field.secret ? root.accentSoft : "white"; selectionColor: root.accent; selectedTextColor: root.inkOnAccent
                font.family: root.face; font.pixelSize: Math.round((field.secret ? 14 : 17) * root.s); font.letterSpacing: field.secret ? 5 : 0
                onAccepted: field.accepted()
                onTextEdited: root.failed = false
                cursorDelegate: Rectangle { visible: entry.activeFocus && entry.text !== "" && !field.secret; width: Math.max(1, Math.round(2 * root.s)); color: root.accent }
                onActiveFocusChanged: if (activeFocus) jump.restart()
            }
            Label { anchors.centerIn: parent; text: field.hint; visible: entry.text === ""; opacity: 0.8; style: Text.Normal; font.pixelSize: Math.round(16 * root.s) }
        }
        Item {
            id: content
            anchors.fill: parent; opacity: Math.max(0, Math.min(1, root.open)); transform: Translate { y: 40 * root.s * (1 - root.open) }
            Rectangle {
                id: name
                visible: !root.askName
                width: Math.round(Math.max(180 * root.s, nameLine.width + 44 * root.s)); height: Math.round(46 * root.s); radius: root.round; color: root.card
                x: Math.round((parent.width - width) / 2); y: Math.round(650 * root.s)
                Row {
                    id: nameLine
                    anchors.centerIn: parent; spacing: Math.round(8 * root.s)
                    Label { anchors.verticalCenter: parent.verticalCenter; text: root.person?.shown || userModel.lastUser; style: Text.Normal; font.pixelSize: Math.round(18 * root.s); font.weight: Font.Bold }
                    Icon { anchors.verticalCenter: parent.verticalCenter; visible: users.count > 1; text: "unfold_more"; font.pixelSize: Math.round(20 * root.s); opacity: 0.8 }
                }
                MouseArea { anchors.fill: parent; enabled: users.count > 1; cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor; onClicked: front.next() }
            }
            Field {                                     // only when SDDM lists nobody
                id: nameField
                visible: root.askName
                x: Math.round((parent.width - width) / 2); y: Math.round(644 * root.s)
                hint: "Name"; onAccepted: password.forceActiveFocus()
            }
            Field {
                id: password
                x: Math.round((parent.width - width) / 2) + eclipse.push; y: Math.round(704 * root.s)
                hint: "Password"; secret: true
                onAccepted: root.enter()
                input.enabled: !root.checking
                Rectangle {
                    anchors.right: parent.right; anchors.rightMargin: 7 * root.s; anchors.verticalCenter: parent.verticalCenter
                    width: Math.round(38 * root.s); height: width; radius: Math.max(0, root.round - 4 * root.s); color: root.accent
                    opacity: password.text !== "" && !root.checking ? 1 : 0.5
                    Behavior on opacity { NumberAnimation { duration: 150 } }
                    Icon { anchors.centerIn: parent; text: "arrow_forward"; color: root.inkOnAccent; font.pixelSize: Math.round(22 * root.s) }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.enter() }
                }
            }
            Label {
                x: Math.round((parent.width - width) / 2); y: password.y + password.height + Math.round(14 * root.s)
                color: root.failed && !root.checking ? root.danger : "white"
                text: root.checking ? "Checking" : root.failed ? "Wrong password, try again" : keyboard.capsLock ? "Caps Lock is on" : ""
                font.pixelSize: Math.round(16 * root.s); font.weight: Font.DemiBold
            }
        }

        // ---------- session and power: a wave fills a button while it is held
        component Words: Row {
            required property var of            // the button they are on
            property color ink: "white"
            property color sign: ink
            spacing: Math.round(10 * root.s)
            Icon { anchors.verticalCenter: parent.verticalCenter; text: parent.of.icon; font.pixelSize: Math.round(22 * root.s); color: parent.sign }
            Label {
                TextMetrics { id: size; text: say.line.of.label; font: say.font }
                id: say
                readonly property var line: parent
                anchors.verticalCenter: parent.verticalCenter; width: Math.ceil(size.advanceWidth) + 1
                text: line.of.told ? "Hold" : line.of.label; color: line.ink; style: Text.Normal; font.pixelSize: Math.round(16 * root.s); font.weight: Font.DemiBold
            }
        }
        component Pill: Rectangle {
            id: pill
            property string icon
            property string label
            property bool hold: false
            property color tone: root.accent
            property real held: 0
            readonly property bool told: brief.running
            signal used()
            width: Math.round(line.width + 40 * root.s); height: Math.round(52 * root.s); radius: root.round
            color: ma.containsMouse || ma.pressed ? root.cardHigh : root.card
            scale: ma.pressed ? 0.97 : 1; Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
            Behavior on color { ColorAnimation { duration: 120 } }
            Canvas {
                id: wave
                property real phase: 0
                anchors.fill: parent; visible: pill.held > 0
                NumberAnimation on phase { running: pill.held > 0; from: 0; to: 2 * Math.PI; duration: 800; loops: Animation.Infinite }
                onPhaseChanged: requestPaint()
                onPaint: {
                    const c = getContext("2d"); c.reset(); if (pill.held <= 0) return
                    c.beginPath(); c.roundedRect(0, 0, width, height, pill.radius, pill.radius); c.clip()
                    const amp = 9 * root.s * Math.sin(Math.min(1, pill.held) * Math.PI), at = width * pill.held
                    c.fillStyle = pill.tone; c.beginPath(); c.moveTo(0, 0)
                    for (let y = 0; y <= height; y += 3) c.lineTo(at + amp * Math.sin(y / height * 5 + phase), y)
                    c.lineTo(at + amp * Math.sin(5 + phase), height); c.lineTo(0, height); c.closePath(); c.fill()
                }
            }
            Words { id: line; of: pill; anchors.centerIn: parent; sign: pill.hold ? pill.tone : "white" }
            // the same words in dark, as far as the wave has come
            Item { width: parent.width * pill.held; height: parent.height; clip: true; visible: pill.held > 0; Words { of: pill; x: line.x; y: line.y; ink: root.inkOnAccent } }
            Timer { id: brief; interval: 1100 }
            MouseArea {
                id: ma
                anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                onClicked: if (!pill.hold) pill.used()
                onPressed: if (pill.hold) { brief.stop(); drain.stop(); fill.start() }
                onReleased: if (pill.hold) { if (pill.held < 1) brief.restart(); fill.stop(); drain.start() }
                onCanceled: { fill.stop(); drain.start() }
            }
            NumberAnimation { id: fill; target: pill; property: "held"; to: 1; duration: 700; onFinished: if (pill.held >= 1) pill.used() }
            NumberAnimation { id: drain; target: pill; property: "held"; to: 0; duration: 200 }
        }
        Row {
            x: Math.round((parent.width - width) / 2); y: Math.round(parent.height - height - 44 * root.s + 30 * root.s * (1 - root.open)); spacing: Math.round(10 * root.s); opacity: content.opacity
            Pill { icon: "desktop_windows"; label: root.desktop?.shown || "Session"; visible: sessions.count > 1; onUsed: root.session = (root.session + 1) % sessions.count }
            Pill { icon: "bedtime"; label: "Sleep"; visible: sddm.canSuspend; hold: true; onUsed: sddm.suspend() }
            Pill { icon: "restart_alt"; label: "Restart"; visible: sddm.canReboot; hold: true; onUsed: sddm.reboot() }
            Pill { icon: "power_settings_new"; label: "Shut down"; tone: root.danger; visible: sddm.canPowerOff; hold: true; onUsed: sddm.powerOff() }
        }
    }
    Component.onCompleted: (askName ? nameField : password).forceActiveFocus()
}
