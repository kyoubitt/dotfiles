import QtQuick
import Quickshell
import "ilya" as Ilya

// Sound: how loud, where it plays, the microphone, and the apps that are playing.
Item {
    id: root
    readonly property real contentHeight: body.contentWantedHeight
    readonly property var out: Ilya.Audio.defaultSink
    readonly property var mic: Ilya.Audio.defaultSource
    // laptops name both of theirs "Microphone": the digital one is built in, the stereo one is the socket
    function micName(node): string {
        const n = Ilya.Audio.friendlyName(node), d = String(node?.description ?? "")
        return n !== "Microphone" ? n : /digital/i.test(d) ? "Built-in microphone" : /stereo|headset/i.test(d) ? "Plugged-in microphone" : n
    }
    function put(node, v: real): void { if (!node?.audio) return; if (v > 0 && node.audio.muted) node.audio.muted = false; Ilya.Audio.setVolume(node, Math.round(v * 100)) }

    PanelBody {
        id: body
        PanelTitle { title: "Sound" }
        Dial {
            readonly property var a: root.out?.audio ?? null
            anchors.horizontalCenter: parent.horizontalCenter
            value: a?.volume ?? 0; off: a?.muted ?? false; fixed: !a
            onMoved: v => root.put(root.out, v); onPressed: Ilya.Audio.toggleMute(root.out)
            Column {
                anchors.centerIn: parent
                BarText { anchors.horizontalCenter: parent.horizontalCenter; text: Math.round(parent.parent.parent.shown * 100); font.pixelSize: BarStyle.px(50); font.weight: Font.Bold; font.features: { "tnum": 1 } }
                BarIcon { readonly property var d: parent.parent.parent; anchors.horizontalCenter: parent.horizontalCenter; size: 22; fill: 1; name: d.off || d.shown <= 0 ? "volume_off" : d.shown < 0.5 ? "volume_down" : "volume_up"; color: d.off ? BarStyle.warning : BarStyle.subtext }
            }
        }
        SoundOutputs {}
        Column {
            visible: !!root.mic; width: parent.width; spacing: 6
            PanelLabel { text: "Microphone" }
            Level {
                readonly property var a: root.mic?.audio ?? null
                value: a?.volume ?? 0; off: a?.muted ?? false; icon: off ? "mic_off" : "mic"
                onMoved: v => root.put(root.mic, v); onIconTapped: Ilya.Audio.toggleMute(root.mic)
            }
            Repeater {
                model: ScriptModel { values: Ilya.Audio.inputs.length > 1 ? [...Ilya.Audio.inputs] : [] }
                delegate: PanelRow {
                    required property var modelData
                    title: root.micName(modelData); icon: "mic"; on: modelData.name === root.mic?.name
                    onTapped: Ilya.Audio.setDefaultInput(modelData)
                    BarIcon { visible: parent.parent.on; name: "check"; size: 18; color: BarStyle.accent }
                }
            }
        }
        Column {
            visible: Ilya.Audio.apps.length > 0; width: parent.width; spacing: 8
            PanelLabel { text: "Apps" }
            SoundApps {}
        }
    }
}
