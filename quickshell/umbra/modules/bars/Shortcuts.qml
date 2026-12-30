pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.services
import qs.modules.common

// Favourite apps, folders, files and links: one list for the left panel and the desktop widget. An app is kept as
// "app:its id", everything else as its path or address.
Singleton {
    id: root
    readonly property var list: [...(Config.options?.bars?.shortcuts ?? [])]
    // what is known about each path: { gone, dir, icons, picture }
    property var facts: ({})
    readonly property string home: Quickshell.env("HOME")

    function save(l: var): void { if (Config.options?.bars) Config.options.bars.shortcuts = l }
    function add(what: string): bool {
        let k = what.trim()
        if (k.startsWith("file://")) { try { k = decodeURIComponent(k.slice(7).replace(/^localhost/, "")) } catch (e) { k = k.slice(7) } }
        if (k.startsWith("~")) k = root.home + k.slice(1)
        if (k.length > 1 && k.endsWith("/") && k.startsWith("/")) k = k.slice(0, -1)
        if (k.endsWith(".desktop") && k.startsWith("/")) { const id = k.split("/").pop().slice(0, -8); if (DesktopEntries.byId(id)) k = "app:" + id }
        if (!/^(\/|app:|https?:\/\/)/.test(k)) return false
        if (!root.list.includes(k)) root.save(root.list.concat([k]))
        return true
    }
    // What was dropped. Qt apps hand their files over through the document portal; without it only the plain text is left.
    function take(drop: var): void {
        const l = drop.urls.length > 0 ? drop.urls : drop.getDataAsString("text/plain").split("\n")
        for (const u of l) root.add(String(u))
        drop.accept(Qt.CopyAction)
    }
    function remove(key: string): void { root.save(root.list.filter(k => k !== key)) }
    function entry(key: string): var { void DesktopEntries.applications.values.length; return key.startsWith("app:") ? DesktopEntries.byId(key.slice(4)) : null }
    function gone(key: string): bool { return key.startsWith("app:") ? !root.entry(key) : root.facts[key]?.gone ?? false }
    function name(key: string): string {
        if (key.startsWith("app:")) return root.entry(key)?.name ?? key.slice(4)
        if (key.startsWith("http")) return key.replace(/^https?:\/\/(www\.)?/, "").split("/")[0]
        return key === root.home ? "Home" : key.split("/").pop() || "/"
    }
    function icon(key: string): string {
        if (key.startsWith("app:")) return AppSearch.resolveIcon(root.entry(key)?.icon ?? "", "application-x-executable")
        if (key.startsWith("http")) return AppSearch.resolveIcon("text-html", "text-x-generic")
        const f = root.facts[key]
        if (f?.picture) return "file://" + key.split("/").map(encodeURIComponent).join("/")
        for (const n of f?.icons ?? []) { const p = Quickshell.iconPath(n, true); if (p !== "") return p }
        return Quickshell.iconPath(f?.dir ? "folder" : "text-x-generic", "text-x-generic")
    }
    function open(key: string): void {
        if (root.gone(key)) return
        if (key.startsWith("app:")) AppSearch.launchEntry(root.entry(key)); else Quickshell.execDetached(["xdg-open", key])
    }
    onListChanged: root.look()
    function look(): void {
        const paths = root.list.filter(k => k.startsWith("/"))
        looker.running = false
        if (paths.length === 0) return
        looker.paths = paths; looker.running = true
    }
    Process {
        id: looker
        property var paths: []
        command: ["sh", "-c", "i=0; for p; do if [ -e \"$p\" ]; then d=; [ -d \"$p\" ] && d=dir; printf '%s\\t%s\\t%s\\n' $i \"$d\" \"$(LC_ALL=C gio info -a standard::icon,standard::content-type -- \"$p\" 2>/dev/null | sed -n 's/^  standard:://p' | tr '\\n' ';')\"; else printf '%s\\tgone\\t\\n' $i; fi; i=$((i+1)); done", "sh", ...paths]
        stdout: StdioCollector {
            onStreamFinished: {
                const next = {}
                for (const l of text.split("\n")) {
                    const c = l.split("\t")
                    if (c.length < 3 || !looker.paths[Number(c[0])]) continue
                    const icons = (c[2].match(/icon: ([^;]*)/)?.[1] ?? "").split(",").map(s => s.trim()).filter(s => s)
                    next[looker.paths[Number(c[0])]] = { gone: c[1] === "gone", dir: c[1] === "dir", icons: icons, picture: /content-type: image\/(png|jpeg|webp|gif|bmp)/.test(c[2]) }
                }
                root.facts = next
            }
        }
    }
}
