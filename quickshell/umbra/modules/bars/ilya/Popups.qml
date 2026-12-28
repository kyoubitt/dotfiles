pragma Singleton
import QtQuick
import Quickshell
import qs
import qs.modules.bars

// Where his faces called qs_manager.sh toggle <name>: opens or closes umbra's bar popup under the clicked item.
QtObject {
    // a click counts once: hover flips and double events inside 300 ms are ignored
    property double last: 0
    function toggle(kind, item) {
        const now = Date.now();
        if (now - last < 300) return;
        last = now;
        const map = { music: "media", wifi: "network", bt: "network", system: "battery", calendar: "today", weather: "today" };
        const k = map[kind] ?? kind;
        if (k === "settings") { GlobalStates.settingsOpen = !GlobalStates.settingsOpen; return; }
        if (k === "launcher" || k === "applauncher") { GlobalStates.searchOpen = !GlobalStates.searchOpen; return; }
        const tab = (kind === "wifi" || kind === "bt") ? kind : "";
        if (GlobalStates.barPopup?.kind === k && (GlobalStates.barPopup?.tab ?? "") === tab) { GlobalStates.barPopup = null; return; }
        const x = item ? item.mapToItem(null, item.width / 2, 0).x : 960;
        // the popup grows out of the tab that was clicked
        const w = item?.QsWindow?.window?.width ?? 0;
        const side = !w ? "" : x < BarState.left.width ? "left" : x > w - BarState.right.width ? "right" : "middle";
        GlobalStates.barPopup = { kind: k, x: Math.round(x), tab: tab, side: side };
    }
}
