pragma Singleton

import QtQuick
import Quickshell
import qs.modules.common
import qs.modules.common.functions

// The installed apps: finding one by its name, and the name and the icon that belong to a window.
Singleton {
    id: root

    property var list: []
    property var prepared: []
    property var guesses: ({})              // what was found for a name before
    function read(): void {
        list = [...DesktopEntries.applications.values].sort((a, b) => a.name.localeCompare(b.name))
        prepared = list.map(e => ({ name: Fuzzy.prepare(e.name), icon: Fuzzy.prepare(e.icon), entry: e }))
        guesses = {}
    }
    Component.onCompleted: read()
    Connections { target: DesktopEntries.applications; function onValuesChanged(): void { calm.restart() } }
    Timer { id: calm; interval: 500; onTriggered: root.read() }
    function find(search: string, key: string): var { return Fuzzy.go(search, prepared, { all: true, key }).map(hit => hit.obj.entry) }
    function fuzzyQuery(search: string): var { return find(search, "name") }

    // ---- icons. Some names have another icon than the one they ask for:
    readonly property var instead: ({
        "code": "visual-studio-code", "code-url-handler": "visual-studio-code", "footclient": "foot", "pavucontrol-qt": "pavucontrol",
        "gnome-tweaks": "org.gnome.tweaks", "wps": "wps-office2019-kprometheus", "wpsoffice": "wps-office2019-kprometheus", "brave-browser": "brave-desktop",
        // These specific icons live behind the icon theme's Dark->Light
        // symlink (apps/scalable is a symlink to the Light variant), which
        // the named icon-theme lookup fails to resolve for some icons even
        // though the files genuinely exist - pointing directly at the file
        // sidesteps that lookup entirely.
        "claude": "/usr/share/icons/Colloid-Purple-Light/apps/scalable/claude.svg",
        "claude-desktop": "/usr/share/icons/Colloid-Purple-Light/apps/scalable/claude.svg",
        "btop": "/usr/share/icons/Colloid-Purple-Light/apps/scalable/btop.svg",
        "CMakeSetup": "/usr/share/icons/Colloid-Purple-Light/apps/scalable/cmake.svg",
        // Same Dark->Light symlink resolution failure as above - LibreOffice's
        // per-app icons all live only behind that symlink in every Colloid variant.
        "libreoffice-writer": "/usr/share/icons/Colloid-Purple-Light/apps/scalable/libreoffice-writer.svg",
        "libreoffice-calc": "/usr/share/icons/Colloid-Purple-Light/apps/scalable/libreoffice-calc.svg",
        "libreoffice-impress": "/usr/share/icons/Colloid-Purple-Light/apps/scalable/libreoffice-impress.svg",
        "libreoffice-draw": "/usr/share/icons/Colloid-Purple-Light/apps/scalable/libreoffice-draw.svg",
        "libreoffice-base": "/usr/share/icons/Colloid-Purple-Light/apps/scalable/libreoffice-base.svg",
        "libreoffice-math": "/usr/share/icons/Colloid-Purple-Light/apps/scalable/libreoffice-math.svg",
        "libreoffice-startcenter": "/usr/share/icons/Colloid-Purple-Light/apps/scalable/libreoffice-startcenter.svg",
        // Cursor's icon id isn't in any installed icon theme (hicolor or Colloid) at
        // all - only the app's own bundled pixmap has it, so point straight at that.
        "co.anysphere.cursor": "/usr/share/pixmaps/co.anysphere.cursor.png",
        // Thunar's actual icon isn't in Colloid at all (dark or light) -
        // only hicolor has it - so it was falling through to a generic
        // mimetype folder glyph instead of Thunar's real branded icon.
        "org.xfce.thunar": "/usr/share/icons/hicolor/scalable/apps/org.xfce.thunar.svg",
        "thunar": "/usr/share/icons/hicolor/scalable/apps/org.xfce.thunar.svg",
    })
    function iconExists(name: string): bool { return name !== "" && Quickshell.iconPath(name, true) !== "" }
    function guessIcon(name): string {
        if (isShell(name)) return "umbra:settings"
        if (!name) return "image-missing"
        if (!(name in guesses)) guesses[name] = guess(name)
        return guesses[name]
    }
    function guess(name: string): string {
        const own = DesktopEntries.heuristicLookup(name)?.icon, first = own || name
        const other = instead[first] ?? instead[first.toLowerCase()]
        if (other || own) return other || own
        const steam = name.match(/^steam_app_(\d+)$/)
        if (steam) return "steam_icon_" + steam[1]
        if (/minecraft/i.test(name)) return "org.prismlauncher.PrismLauncher"      // the launcher in use, in its real colours
        if (/polkit|gcr.prompter/.test(name)) return "system-lock-screen"
        const last = name.split(".").pop(), small = name.toLowerCase()
        return [name, small, last, last.toLowerCase(), small.replace(/[\s_]+/g, "-")].find(iconExists)
            ?? [find(name, "icon")[0]?.icon, find(name, "name")[0]?.icon].find(i => i && iconExists(i)) ?? name
    }
    // where a picture for it is: an icon's name or a file
    function resolveIcon(icon: string, fallback = "image-missing"): string {
        return !icon ? Quickshell.iconPath(fallback, "") : icon.startsWith("/") ? "file://" + icon : fallback === "" ? Quickshell.iconPath(icon, true) : Quickshell.iconPath(icon, fallback)
    }
    function getIconSource(name: string, fallback = "image-missing"): string { return resolveIcon(guessIcon(name), fallback) }

    // The shell's own windows all carry the class org.quickshell; their title tells them apart.
    function isShell(appId): bool { return /^(org\.)?quickshell$/i.test(String(appId ?? "")) }
    function windowIcon(appId, title): string {
        if (root.isShell(appId)) return title === "Orbit" ? Directories.assetsPath + "/icons/orbit.svg" : "umbra:settings"
        return root.lookupDesktopEntry(appId)?.icon || root.guessIcon(appId)
    }
    // What an app is called, in words: never "org.something.app"
    function windowName(appId, title): string {
        if (root.isShell(appId)) return title === "Orbit" ? "Orbit" : title || "Umbra"
        const id = String(appId ?? ""), own = root.lookupDesktopEntry(id)?.name
        if (own) return own
        const last = id.split(".").pop().replace(/[-_]+/g, " ").trim()
        return last === "" ? title || "Window" : last[0].toUpperCase() + last.slice(1)
    }
    // Icons drawn here, in the wallpaper's colour: an eclipse whose light has the teeth of a gear.
    function drawnIcon(name, tone): string {
        const c = String(tone), hex = c.length === 9 ? "#" + c.slice(3) : c
        return "data:image/svg+xml;utf8," + encodeURIComponent(`<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 128 128"><defs><radialGradient id="g" cx=".62" cy=".3" r=".8"><stop offset="0" stop-color="${hex}" stop-opacity=".42"/><stop offset="1" stop-color="${hex}" stop-opacity="0"/></radialGradient></defs><rect x="4" y="4" width="120" height="120" rx="34" fill="#121216"/><rect x="4" y="4" width="120" height="120" rx="34" fill="url(#g)"/><circle cx="64" cy="64" r="41" fill="none" stroke="${hex}" stroke-width="13" stroke-dasharray="16.1 16.1" stroke-dashoffset="8"/><circle cx="64" cy="64" r="33" fill="none" stroke="${hex}" stroke-width="9"/><circle cx="60.5" cy="67.5" r="30" fill="#08080a"/><circle cx="87" cy="41" r="5.5" fill="#fff"/></svg>`)
    }

    // Desktop entry for a window class / desktop id, tolerant of case and the
    // reverse-domain prefix (org.gnome.Nautilus <-> nautilus).
    function lookupDesktopEntry(appId) {
        if (!appId || appId.length === 0) return null
        const direct = DesktopEntries.heuristicLookup(appId)
        if (direct) return direct
        const lowered = String(appId).toLowerCase()
        const tail = lowered.split(".").pop()
        for (const entry of DesktopEntries.applications.values) {
            const id = String(entry.id ?? "").toLowerCase().replace(/\.desktop$/, "")
            const wm = String(entry.startupClass ?? "").toLowerCase()
            if (id === lowered || wm === lowered || id.split(".").pop() === tail) return entry
        }
        return null
    }

    function launchEntry(entry: var): bool { entry?.execute(); return !!entry }
}
