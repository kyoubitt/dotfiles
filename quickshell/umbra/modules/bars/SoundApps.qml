import QtQuick
import Quickshell
import "core" as Core

// A slider for every app that is making sound; its icon mutes it.
Column {
    id: root
    width: parent?.width ?? 300; spacing: 2
    function icon(node): string {
        if (Core.Audio.isOrbit(node)) return "file://" + Quickshell.shellPath("assets/icons/orbit.svg")
        const p = node?.properties ?? {}
        for (const k of [p["application.icon-name"], p["application.process.binary"], p["application.name"]]) {
            if (!k) continue
            const e = DesktopEntries.heuristicLookup(String(k)), path = Quickshell.iconPath(e?.icon ?? String(k).toLowerCase(), true)
            if (path !== "") return path
        }
        return ""
    }
    Repeater {
        model: ScriptModel { values: [...Core.Audio.apps] }
        delegate: Level {
            required property var modelData
            label: Core.Audio.getNodeAppName(modelData); image: root.icon(modelData); icon: "graphic_eq"
            value: modelData.audio?.volume ?? 0; off: modelData.audio?.muted ?? false
            onMoved: v => { if (!modelData.audio) return; if (v > 0 && modelData.audio.muted) modelData.audio.muted = false; Core.Audio.setVolume(modelData, Math.round(v * 100)) }
            onIconTapped: Core.Audio.toggleMute(modelData)
        }
    }
}
