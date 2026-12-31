import QtQuick
import QtQuick.Effects
import qs.services
import qs.modules.common
import qs.modules.bars

// A clock on a biscuit: ticks round the edge, the time in figures behind the hands, the day and the month on two small tags.
Item {
    id: root
    implicitWidth: 230; implicitHeight: 230
    readonly property date now: DateTime.clock.date
    readonly property color plate: WallustTheme.rawBackground
    readonly property color ink: WallustTheme.textPrimary
    property int second: 0
    Timer { interval: 1000; repeat: true; running: root.visible; triggeredOnStart: true; onTriggered: root.second = new Date().getSeconds() }
    layer.enabled: true
    layer.effect: MultiEffect { shadowEnabled: true; shadowColor: "#000000"; shadowOpacity: 0.3; shadowBlur: 0.4; shadowVerticalOffset: 2 }
    Blob { anchors { fill: parent; margins: 2 } bumps: 14; depth: 0.045; color: root.plate }
    Repeater {
        model: 60
        Item {
            required property int index
            anchors { fill: parent; margins: 21 } rotation: index * 6
            Rectangle { anchors.horizontalCenter: parent.horizontalCenter; width: parent.index % 5 ? 2 : 4; height: parent.index % 5 ? 7 : 17; radius: 2; color: root.ink; opacity: 0.9; antialiasing: true }
        }
    }
    Column {
        anchors.centerIn: parent; spacing: -8
        component Two: Text { anchors.horizontalCenter: parent.horizontalCenter; font { family: "Google Sans Flex"; pixelSize: 70; weight: Font.Bold; features: { "tnum": 1 } } color: Qt.tint(root.plate, Qt.alpha(root.ink, 0.52)); renderType: Text.CurveRendering; height: 78; verticalAlignment: Text.AlignVCenter }
        Two { text: String(root.now.getHours()).padStart(2, "0") }
        Two { text: String(root.now.getMinutes()).padStart(2, "0") }
    }
    component Hand: Item { property real turn; property real long; property real wide; property color color; anchors.centerIn: parent; rotation: turn; Rectangle { width: parent.wide; height: parent.long; radius: width / 2; x: -width / 2; y: -height + width / 2; color: parent.color; antialiasing: true } }
    Hand { turn: root.now.getMinutes() * 6; long: 86; wide: 11; color: root.ink }
    Hand { turn: (root.now.getHours() % 12 + root.now.getMinutes() / 60) * 30; long: 72; wide: 20; color: BarStyle.accent }
    Rectangle { anchors.centerIn: parent; width: 6; height: 6; radius: 3; color: root.plate }
    Item { anchors.fill: parent; rotation: root.second * 6; Rectangle { anchors.horizontalCenter: parent.horizontalCenter; y: 33; width: 20; height: 20; radius: 10; color: BarStyle.accent } }
    component Tag: Blob { property alias text: words.text; width: 64; height: 64; Text { id: words; anchors.centerIn: parent; font { family: "Google Sans Flex"; pixelSize: 29; weight: Font.Black } renderType: Text.CurveRendering } property alias ink: words.color }
    Tag { bumps: 5; depth: 0.07; color: Appearance.thirdPlate; ink: Appearance.thirdInk; text: root.now.getDate() }
    Tag { anchors { right: parent.right; bottom: parent.bottom } bumps: 2; depth: 0.05; rotation: 0; color: Appearance.second; ink: Appearance.secondInk; text: root.now.getMonth() + 1 }
}
