import QtQuick
import Quickshell
import "ilya" as Ilya

// Sound: how loud, where it plays, the microphone, and the apps that are playing.
Item {
    id: root
    readonly property real contentHeight: body.contentWantedHeight
    readonly property var out: Ilya.Audio.defaultSink
    readonly property var mic: Ilya.Audio.defaultSource
    function deviceIcon(n: string): string { const k = n.toLowerCase(); return k.includes("head") ? "headphones" : k.includes("hdmi") ? "tv" : k.includes("micro") ? "mic" : "speaker" }
    // laptops name both of theirs "Microphone": the digital one is built in, the stereo one is the socket
    function micName(node): string {
        const n = Ilya.Audio.friendlyName(node), d = String(node?.description ?? "")
        return n !== "Microphone" ? n : /digital/i.test(d) ? "Built-in microphone" : /stereo|headset/i.test(d) ? "Plugged-in microphone" : n
    }
    function appIcon(node): string {
        const p = node?.properties ?? {}
        for (const k of [p["application.icon-name"], p["application.process.binary"], p["application.name"]]) {
            if (!k) continue
            const e = DesktopEntries.heuristicLookup(String(k)), path = Quickshell.iconPath(e?.icon ?? String(k).toLowerCase(), true)
            if (path !== "") return path
        }
        return ""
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
        // where it plays
        Row {
            anchors.horizontalCenter: parent.horizontalCenter; spacing: 4
            Repeater {
                model: ScriptModel { values: [...Ilya.Audio.outputs] }
                delegate: Column {
                    id: dev
                    required property var modelData
                    readonly property string name: Ilya.Audio.friendlyName(modelData)
                    width: Math.min(104, Math.floor((body.width - 36) / Math.max(1, Ilya.Audio.outputs.length))); spacing: 6
                    BarButton {
                        SoftLight { z: -1; anchors.centerIn: parent; width: 92; height: 92; on: parent.parent.toggled }
                        anchors.horizontalCenter: parent.horizontalCenter; width: 54; height: 54; radius: 27; tone: "plain"
                        toggled: dev.modelData.name === root.out?.name; onTapped: Ilya.Audio.setDefaultOutput(dev.modelData)
                        BarIcon { anchors.centerIn: parent; name: root.deviceIcon(dev.name); size: 22; fill: parent.parent.toggled ? 1 : 0; color: parent.parent.ink }
                    }
                    BarText { width: parent.width; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight; text: dev.name; font.pixelSize: BarStyle.px(13); font.weight: dev.modelData.name === root.out?.name ? Font.DemiBold : Font.Normal; color: dev.modelData.name === root.out?.name ? BarStyle.text : BarStyle.subtext }
                }
            }
        }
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
            Repeater {
                model: ScriptModel { values: [...Ilya.Audio.apps] }
                delegate: Level {
                    required property var modelData
                    label: Ilya.Audio.getNodeAppName(modelData); image: root.appIcon(modelData); icon: "graphic_eq"
                    value: modelData.audio?.volume ?? 0; off: modelData.audio?.muted ?? false
                    onMoved: v => root.put(modelData, v); onIconTapped: Ilya.Audio.toggleMute(modelData)
                }
            }
        }
    }
}
