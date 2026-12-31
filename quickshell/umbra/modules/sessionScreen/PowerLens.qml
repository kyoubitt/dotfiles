import QtQuick
import qs.modules.bars
import qs.modules.common
import qs.modules.common.widgets
import qs.services
import qs.modules.sounds

// A button of the power menu: a round lens over the wallpaper with its name under it. Held, it fills with liquid, and full it
// acts (HoldLogic). A tap only makes it hop.
Item {
    id: root
    required property var action                    // { icon, label, weight, danger }
    required property ShaderEffectSource backdrop
    property point origin                           // where it is on the backdrop
    property bool selected: false
    readonly property alias hovered: hold.hovered
    readonly property bool awake: hold.resting || hold.level > 0.001
    readonly property color tone: action.danger ? "#e5534b" : BarStyle.accent
    readonly property int across: 128
    signal activated()
    signal tapped()
    function press(): void { hold.keyDown() }
    function release(): void { hold.keyUp() }
    width: across; height: across + 40

    component Sign: BarIcon { name: root.action.icon; size: 42; fill: 1; x: (root.across - width) / 2 }

    Item {
        id: lens
        property real hop: 0
        y: -hop; width: root.across; height: root.across
        scale: hold.holding ? 0.97 : root.awake ? 1.04 : 1
        Behavior on scale { NumberAnimation { duration: BarStyle.motionNormal; easing.type: Easing.OutBack } }

        GlassPane {
            anchors.fill: parent
            backdrop: root.backdrop; origin: Qt.point(root.origin.x, root.origin.y - lens.hop)
            radius: width / 2; bevel: 46; bend: 62; frost: 1.5
            color: Qt.alpha(BarStyle.surface, root.awake ? 0.14 : 0.34)
            Behavior on color { ColorAnimation { duration: BarStyle.motionFast } }
        }
        Sign { y: (root.across - height) / 2; color: "#ffffff" }
        Liquid { anchors.fill: parent; visible: hold.level > 0.001; level: hold.level; tone: root.tone; wave: 14 * Math.sin(Math.PI * hold.level) }
        // the icon under the surface, dark on the liquid
        Item {
            y: parent.height - height; width: parent.width; height: parent.height * hold.level; clip: true
            Sign { y: (root.across - height) / 2 - parent.y; color: root.action.danger ? "#ffffff" : BarStyle.inkOnAccent }
        }
        // the liquid is behind the rim
        GlassPane { anchors.fill: parent; visible: hold.level > 0.001; radius: width / 2; bevel: 46; color: "transparent" }
        Rectangle { id: spark; anchors.fill: parent; radius: width / 2; color: "#ffffff"; opacity: 0 }

        HoldLogic {
            id: hold
            anchors.fill: parent
            weight: root.action.weight ?? 1; selected: root.selected
            base: Math.max(0.2, (Config.options?.bars?.power?.hold ?? 650) / 1000 - 0.1)
            onHoldingChanged: if (holding && !fired) Sounds.charge(); else Sounds.chargeEnd()
            onActivated: { Sounds.chargeEnd(); Sounds.power("done"); flash.start(); root.activated() }
            onTapped: { hopping.restart(); root.tapped() }
        }
    }
    BarText {
        y: root.across + 16; anchors.horizontalCenter: parent.horizontalCenter
        text: root.action.label; color: "#ffffff"; style: Text.Raised; styleColor: "#80000000"
        font.pixelSize: BarStyle.px(16); font.weight: Font.Bold
    }
    NumberAnimation { id: flash; target: spark; property: "opacity"; from: 0.6; to: 0; duration: 420; easing.type: Easing.OutExpo }
    SequentialAnimation {
        id: hopping
        NumberAnimation { target: lens; property: "hop"; to: 9; duration: 90; easing.type: Easing.OutQuad }
        NumberAnimation { target: lens; property: "hop"; to: 0; duration: 340; easing.type: Easing.OutBounce }
    }
}
