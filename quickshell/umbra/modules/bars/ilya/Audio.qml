pragma Singleton
import QtQuick
import QtQml
import Quickshell
import Quickshell.Services.Pipewire

import "AudioCache.js" as AudioCache

Singleton {
    id: root

    function pipewireNodes() {
        try {
            const model = Pipewire.nodes;
            const list = model ? model.values : null;
            return list ? list : [];
        } catch (e) {
            return [];
        }
    }

    property var trackedNodes: []

    function refreshTrackedNodes() {
        const list = root.pipewireNodes();
        root.trackedNodes = list ? list : [];
    }

    Connections {
        target: Pipewire.nodes ?? null
        ignoreUnknownSignals: true
        function onValuesChanged() {
            root.refreshTrackedNodes();
        }
    }

    Component.onCompleted: {
        root.refreshTrackedNodes();
        root.refreshActiveStream();
    }

    PwObjectTracker {
        objects: root.trackedNodes
    }

    // helper streams of our own shell (cava's capture, UI sounds) and nameless ones are not apps
    function isHelperStream(node) {
        const p = node?.properties ?? ({});
        const name = String(p["application.name"] ?? "").toLowerCase();
        const bin = String(p["application.process.binary"] ?? "").toLowerCase();
        const media = String(p["media.name"] ?? "").toLowerCase();
        if (name === "" || name === "unknown app" || name.includes("cava") || bin.includes("cava")) return true;
        if (name === "quickshell" || bin === "quickshell" || bin === "qs") return true;
        if (bin === "pw-play" || name === "pw-play" || media.includes("umbra-sfx")) return true;
        return false;
    }

    function isUmbraStream(node) {
        if (!node || !node.properties) return false;
        let p = node.properties;
        let appId = p["application.id"] || "";
        let appName = p["application.name"] || "";
        if (appId === "umbra-sfx" || appId === "umbra" || appId === "org.umbra.sfx") return true;
        if (appName === "umbra-sfx" || appName === "umbra") return true;
        if (p["node.group"] === "umbra-audio" || p["node.link-group"] === "umbra-audio") return true;
        let mediaFile = p["media.filename"] || p["media.name"] || "";
        if (mediaFile.indexOf("assets/sounds/") !== -1) return true;
        return false;
    }

    readonly property var outputs: {
        let arr = [];
        for (const n of root.pipewireNodes()) {
            if (!n.isStream && n.isSink && n.audio && n.name !== "umbra_equalizer") arr.push(n);   // our filter is not a place to play
        }
        return AudioCache.updateOutputs(arr);
    }

    readonly property var inputs: {
        let arr = [];
        for (const n of root.pipewireNodes()) {
            if (!n.isStream && !n.isSink && n.audio
                && n.properties?.["device.class"] !== "monitor"
                && !n.name?.endsWith(".monitor")) {
                arr.push(n);
            }
        }
        return AudioCache.updateInputs(arr);
    }

    readonly property var apps: {
        let arr = [];
        for (const n of root.pipewireNodes()) {
            if (n.isStream && n.audio
                && n.properties?.["application.id"] !== "org.PulseAudio.pavucontrol"
                && !isUmbraStream(n)
                && !isHelperStream(n)) {
                arr.push(n);
            }
        }
        return AudioCache.updateApps(arr);
    }

    function computeHasActiveStream(list) {
        try {
            for (const n of list ?? []) {
                if (!n || !n.audio) continue;
                let p = n.properties;
                if (!p || p["media.class"] !== "Stream/Output/Audio") continue;
                let corked = p["pulse.corked"];
                if (corked === "true" || corked === true) continue;
                if (n.audio.muted || (n.audio.volume !== undefined && n.audio.volume <= 0.001)) continue;
                return true;
            }
        } catch (e) {
        }
        return false;
    }

    property bool hasActiveStream: false

    function refreshActiveStream() {
        const active = root.computeHasActiveStream(root.apps) === true;
        if (root.hasActiveStream !== active) root.hasActiveStream = active;
    }

    onAppsChanged: root.refreshActiveStream()

    Instantiator {
        model: root.apps

        delegate: QtObject {
            id: streamWatch
            required property var modelData

            property Connections nodeConnections: Connections {
                target: streamWatch.modelData
                ignoreUnknownSignals: true
                function onPropertiesChanged() { root.refreshActiveStream(); }
            }

            property Connections audioConnections: Connections {
                target: streamWatch.modelData ? streamWatch.modelData.audio : null
                ignoreUnknownSignals: true
                function onMutedChanged() { root.refreshActiveStream(); }
                function onVolumesChanged() { root.refreshActiveStream(); }
            }
        }
    }

    readonly property PwNode defaultSink: Pipewire.defaultAudioSink

    readonly property string activeOutputName: root.defaultSink && root.defaultSink.name ? root.defaultSink.name : ""
    readonly property PwNode defaultSource: Pipewire.defaultAudioSource

    function setDefaultOutput(node) {
        if (node) Pipewire.preferredDefaultAudioSink = node;
    }

    function setDefaultInput(node) {
        if (node) Pipewire.preferredDefaultAudioSource = node;
    }

    function toggleMute(node) {
        if (node && node.audio) node.audio.muted = !node.audio.muted;
    }

    function setVolume(node, pct) {
        if (node && node.audio) node.audio.volume = Math.max(0, Math.min(1.5, pct / 100.0));
    }

    function getNodeName(node) {
        if (!node) return "";
        return node.properties?.["device.description"] || node.description || node.name || "Unknown Device";
    }

    // 'Raptor Lake High Definition Audio Controller Headphones' becomes 'Headphones'; the technical id stays as the small line
    function friendlyName(node) {
        let d = getNodeName(node);
        if (!node || node.isStream) return d;
        const ci = d.toLowerCase().lastIndexOf("controller ");
        if (ci !== -1) d = d.slice(ci + "controller ".length);
        const l = d.toLowerCase();
        if (/head(phone|set)/.test(l)) return /headset/.test(l) ? "Headset" : "Headphones";
        if (/speaker/.test(l)) return "Speakers";
        if (/microphone|\bmic\b/.test(l)) return /headset/.test(l) ? "Headset microphone" : "Microphone";
        if (/hdmi|displayport/.test(l)) return "HDMI / DisplayPort";
        d = d.replace(/\s*\((analog|digital)[^)]*\)\s*$/i, "").replace(/\s+(analog|digital)\s+(stereo|mono|output|input)$/i, "");
        return d.length > 0 ? d : getNodeName(node);
    }

    // Orbit's own player (Soloist) calls itself Spotify too. Its stream doesn't say which program it is from, the one of
    // the Spotify app does.
    function isOrbit(node) {
        const p = node?.properties ?? ({}), from = p["application.process.binary"] ?? "";
        return from === "soloist" || (from === "" && p["application.name"] === "Spotify" && p["node.name"] === "spotify");
    }

    function getNodeAppName(node) {
        if (!node) return "";
        if (isOrbit(node)) return "Orbit";
        return node.properties?.["application.name"] || node.properties?.["application.process.binary"] || node.description || "Unknown App";
    }
}
