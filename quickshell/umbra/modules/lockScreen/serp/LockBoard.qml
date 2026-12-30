import QtQuick
import qs.services
import qs.modules.common
import qs.modules.bars

// The panel, 1280 x 566, a pane of clear glass. The middle opens first, then the wings. Where things are and how they open
// comes from serpantinum (ilyamiro, AGPL-3.0).
Item {
    id: root
    required property var lock
    required property string userName
    property bool open: false
    property ShaderEffectSource backdrop
    property point origin                   // where the panel is on the backdrop
    property real centerReveal: 0
    property real wingsReveal: 0
    property real foldScale: 1
    property alias field: field
    signal submitted(string text)
    signal typed(string text)
    signal refocus()

    readonly property bool reader: root.lock.fingerprint !== ""
    readonly property real drop: reader ? 0 : 69        // without a reader the middle moves down into its place
    readonly property real coreWidth: 440
    readonly property color tile: Qt.alpha(LockTheme.text, 0.1)
    readonly property string statusText: lock.failed ? "Access denied" : lock.verifying ? "Authenticating..." : BarState.capsOn ? "Caps Lock is on" : field.text.length > 0 ? "Enter password" : "Locked"
    width: 1280; height: 566

    SubscriptionGate { target: LockNotes; wanted: root.centerReveal > 0.01 }

    Rectangle {
        id: shell
        width: root.coreWidth + root.wingsReveal * (root.width - root.coreWidth); height: root.height
        x: (root.width - width) / 2; y: root.open ? 0 : 90
        Behavior on y { NumberAnimation { duration: 250; easing.type: Easing.OutCubic } }
        radius: 28; color: "transparent"; clip: true
        opacity: root.centerReveal; visible: opacity > 0.01
        scale: (0.92 + root.centerReveal * 0.08) * root.foldScale
        GlassPane {
            anchors.fill: parent; radius: shell.radius; color: LockTheme.glass
            backdrop: root.backdrop; origin: Qt.point(root.origin.x + shell.x, root.origin.y + shell.y); bevel: 20; bend: 30; frost: 16
        }

        Item {
            x: (shell.width - root.width) / 2; width: root.width; height: root.height

            // ---- left: weather and the computer
            Wing { x: 20; y: 20; width: 380; height: 190; WeatherFaceFull {} }
            Wing { x: 20; y: 218; width: 186; height: 160; UsageFaceBase { type: "cpu" } }
            Wing { x: 214; y: 218; width: 186; height: 160; UsageFaceBase { type: "ram" } }
            Wing { x: 20; y: 386; width: 186; height: 160; UsageFaceBase { type: "temp" } }
            Wing { x: 214; y: 386; width: 186; height: 160; UsageFaceBase { type: "disk" } }

            // ---- middle: you and the password
            LockFace { x: 540; y: 20 + root.drop }
            Pill { x: 450; buttonIcon: "󰀉"; buttonText: root.userName }
            Pill { x: 645; buttonIcon: "󰌾"; buttonText: root.statusText; textColor: root.lock.failed ? LockTheme.red : LockTheme.text }
            PasswordInput {
                id: field
                x: 450; y: 288 + root.drop; width: 380; height: 44
                lockBoxColor: Qt.alpha(LockTheme.text, 0.1); baseColor: root.tile
                accentColor: LockTheme.mauve; cornerRadius: LockTheme.borderRadius
                horizontalPadding: 12; fontPixelSize: 14; horizontalAlignment: TextInput.AlignHCenter
                placeholderText: "Enter password"
                enabled: !root.lock.unlocking
                hasError: root.lock.failed; isBusy: root.lock.verifying; isWidgetVisible: root.open
                onAccepted: text => root.submitted(text)
                onTextEdited: text => root.typed(text)
            }
            Chip {
                readonly property string layout: NiriService.keyboardLayoutNames[NiriService.currentKeyboardLayoutIndex] ?? ""
                x: (battery.visible ? 600 : 640) - width / 2; width: Math.max(52, implicitWidth); visible: layout !== ""
                buttonIcon: "󰌌"; buttonText: (layout.match(/\((\w{2,3})\)/)?.[1] ?? layout.slice(0, 2)).toUpperCase()
                onClicked: { if (NiriService.keyboardLayoutNames.length > 1) NiriService.send({ Action: { SwitchLayout: { layout: "Next" } } }); root.refocus() }
            }
            Chip {
                id: battery
                readonly property int level: Math.round(Battery.percentage * 100)
                x: 685 - width / 2; width: implicitWidth; visible: Battery.available
                buttonIcon: Battery.isCharging ? "󰂄" : level > 20 ? "󰁹" : "󰂃"; buttonText: level + "%"
                textColor: Battery.isCharging ? LockTheme.green : level <= 15 ? LockTheme.red : level <= 25 ? LockTheme.peach : LockTheme.text
                onClicked: root.refocus()
            }
            LockReader { lock: root.lock; x: 640 - width / 2; y: 450 - 36 }

            // ---- right: what came in, and the song
            Wing {
                x: 860; y: 20; width: 400; height: 422
                NotificationBox {
                    anchors.fill: parent
                    baseColor: root.tile; borderWidth: 1; borderColor: Qt.alpha(LockTheme.text, 0.06); hasShadow: false
                    cornerRadius: 16; cardRadius: 12; emptyGraphicSize: 110
                }
            }
            Wing { x: 860; y: 450; width: 400; height: 96; MusicFace { allowed: Config.options?.bars?.lock?.music ?? true } }
        }
    }

    component Wing: Item { opacity: root.wingsReveal; visible: opacity > 0.01 }
    component Pill: ClickButton {
        y: 236 + root.drop; width: 185; height: 44
        cornerRadius: LockTheme.borderRadius; horizontalPadding: 16; iconFontSize: 15; textFontSize: 13; accentColor: root.tile
        onClicked: root.refocus()
    }
    component Chip: ClickButton { y: 346 + root.drop; height: 36; cornerRadius: LockTheme.borderRadius; accentColor: root.tile }
}
