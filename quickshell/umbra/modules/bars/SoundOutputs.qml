import QtQuick
import Quickshell
import "ilya" as Ilya

// Where the sound plays: one button per output, the one in use lit.
Row {
    id: root
    readonly property var out: Ilya.Audio.defaultSink
    function icon(n: string): string { const k = n.toLowerCase(); return k.includes("head") ? "headphones" : k.includes("hdmi") ? "tv" : k.includes("micro") ? "mic" : "speaker" }
    anchors.horizontalCenter: parent?.horizontalCenter
    spacing: 4
    Repeater {
        model: ScriptModel { values: [...Ilya.Audio.outputs] }
        delegate: Column {
            id: dev
            required property var modelData
            readonly property string name: Ilya.Audio.friendlyName(modelData)
            readonly property bool used: modelData.name === root.out?.name
            width: Math.min(104, Math.floor(((root.parent?.width ?? 344) - 36) / Math.max(1, Ilya.Audio.outputs.length))); spacing: 6
            BarButton {
                anchors.horizontalCenter: parent.horizontalCenter; width: 54; height: 54; radius: 27; tone: "plain"
                toggled: dev.used; onTapped: Ilya.Audio.setDefaultOutput(dev.modelData)
                BarIcon { anchors.centerIn: parent; name: root.icon(dev.name); size: 22; fill: parent.parent.toggled ? 1 : 0; color: parent.parent.ink }
            }
            BarText { width: parent.width; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight; text: dev.name; font.pixelSize: BarStyle.px(13); font.weight: dev.used ? Font.DemiBold : Font.Normal; color: dev.used ? BarStyle.text : BarStyle.subtext }
        }
    }
}
