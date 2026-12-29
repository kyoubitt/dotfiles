.pragma library

// What KDE Connect says over D-Bus (busctl --json=short), made safe to show. Names come from other people's phones on the
// same network, so they are cut short and lose everything that is not a plain character.
var service = "org.kde.kdeconnect", root = "/modules/kdeconnect"

function parse(text) { try { return JSON.parse(text) } catch (e) { return null } }
// the first value of an answer: {"type":"as","data":[["a","b"]]}
function body(text) { const m = parse(text); return m && Array.isArray(m.data) ? m.data[0] : null }
function goodId(id) { return typeof id === "string" && /^[A-Za-z0-9_-]{1,80}$/.test(id) }
function path(id, plugin) { return root + "/devices/" + id + (plugin ? "/" + plugin : "") }
function clean(text, most) {
    const t = String(text ?? "").replace(/[\u0000-\u001f\u007f-\u009f\u200b-\u200f\u2028-\u202e\u2060-\u2069\ufeff]/g, " ").replace(/\s+/g, " ").trim()
    return t.length > most ? t.slice(0, most - 1) + "…" : t
}
function value(map, key, kind, or) { const v = map?.[key]?.data; return typeof v === kind ? v : or }

function device(id, map) {
    if (!map || typeof map !== "object" || Array.isArray(map)) return null
    const kind = value(map, "type", "string", "")
    return { id: id, name: clean(value(map, "name", "string", ""), 40) || "Phone", icon: ({ tablet: "tablet_android", laptop: "laptop", desktop: "computer", tv: "tv" })[kind] ?? "smartphone",
        paired: value(map, "isPaired", "boolean", false), reachable: value(map, "isReachable", "boolean", false),
        asks: value(map, "isPairRequestedByPeer", "boolean", false), asked: value(map, "isPairRequested", "boolean", false),
        key: clean(value(map, "verificationKey", "string", ""), 12), charge: -1, charging: false }
}
function battery(map) {
    const c = value(map, "charge", "number", -1)
    return { charge: value(map, "hasBattery", "boolean", true) && c >= 0 && c <= 100 ? Math.round(c) : -1, charging: value(map, "isCharging", "boolean", false) }
}

// One line of `busctl monitor`: { what: "read" | "up" | "down" | "battery", id, charge, charging }, or null for the many
// that do not matter here (messages, music, the keyboard...).
var matters = ["deviceListChanged", "deviceVisibilityChanged", "pairingRequestsChanged", "pairStateChanged", "reachableChanged", "nameChanged", "pairingFailed", "pluginsChanged"]
function heard(line) {
    if (line.length > 20000) return null
    const m = parse(line)
    if (!m || m.type !== "signal") return null
    const d = m.payload?.data ?? []
    if (m.member === "NameOwnerChanged") return d[0] === service ? { what: d[2] ? "up" : "down" } : null
    if (m.interface === service + ".device.battery" && m.member === "refreshed") {
        const id = String(m.path ?? "").split("/")[4]
        return goodId(id) && typeof d[0] === "boolean" && typeof d[1] === "number" ? Object.assign({ what: "battery", id: id }, battery({ charge: { data: d[1] }, isCharging: { data: d[0] } })) : null
    }
    return matters.includes(m.member) ? { what: "read" } : null
}

// "192.168.1.0/24": the network this computer is on, from `ip -j -4 route`. A VPN has no gateway, so it is passed over.
function network(text) {
    const all = parse(text)
    if (!Array.isArray(all)) return ""
    const ways = all.filter(r => r.dst === "default" && r.gateway && r.dev).sort((a, b) => (a.metric ?? 0) - (b.metric ?? 0))
    for (const w of ways) {
        const r = all.find(r => r.dev === w.dev && r.scope === "link" && /^\d{1,3}(\.\d{1,3}){3}\/\d{1,2}$/.test(r.dst))
        if (r) return r.dst
    }
    return ""
}
function firewall(net) { return net === "" ? "" : ["tcp", "udp"].map(p => "sudo ufw allow from " + net + " to any port 1714:1764 proto " + p).join(" && ") }

function url(path) { return "file://" + path.split("/").map(encodeURIComponent).join("/") }
