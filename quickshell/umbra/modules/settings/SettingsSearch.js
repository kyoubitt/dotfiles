.pragma library

// The settings search: one entry per row and per keyboard shortcut. An entry is found when every word typed is somewhere in
// it. Each word counts for the best place it is in, and entries that count the same stay in the order of the pages.

// pages: [{ name, groups: [{ title, rows: [{ label, hint, opts }] }] }], binds: [{ name, key }]
function buildIndex(pages, binds) {
    const out = []
    for (let p = 0; p < pages.length; p++) {
        const pg = pages[p]
        for (let g = 0; g < (pg.groups ?? []).length; g++) {
            const grp = pg.groups[g]
            for (let r = 0; r < grp.rows.length; r++) {
                const row = grp.rows[r]
                if (!row.label || row.t === "overview") continue
                const opts = (row.opts ?? []).map(o => typeof o === "object" ? String(o.l) : String(o)).join(" ")
                out.push({ id: "p" + p + "g" + g + "r" + r, page: p, pageName: pg.head === pg.name ? pg.name : pg.head + "  ›  " + pg.name, group: grp.title, label: row.label,
                    hint: row.hint ?? "", words: opts })
            }
        }
    }
    for (const b of (binds ?? []))
        out.push({ id: "bind:" + b.key, page: pages.findIndex(x => x.name === "Shortcuts"), pageName: "You  ›  Shortcuts", group: "",
            label: b.name, hint: b.key.replace("Mod", "Super"), words: b.key })
    return out
}

function wordsOf(query) { return String(query ?? "").toLowerCase().match(/\S+/g) ?? [] }

// where a word can be, the best place first
const places = [
    (e, w) => e.label.toLowerCase().startsWith(w),
    (e, w) => (" " + e.label.toLowerCase()).includes(" " + w),
    (e, w) => e.label.toLowerCase().includes(w),
    (e, w) => (e.words ?? "").toLowerCase().includes(w),
    (e, w) => e.hint.toLowerCase().includes(w),
    (e, w) => ((e.group ?? "") + "\n" + e.pageName).toLowerCase().includes(w)
]
function search(index, query) {
    const typed = wordsOf(query), found = places.map(() => [])
    if (!typed.length) return []
    for (const entry of index) {
        const at = typed.map(w => places.findIndex(is => is(entry, w)))
        if (!at.includes(-1)) found[Math.min(...at)].push({ entry, far: at.reduce((a, b) => a + b) })
    }
    return [].concat(...found.map(same => same.sort((a, b) => a.far - b.far))).slice(0, 40).map(f => f.entry)
}

// The text as StyledText with every word of the query in bold and the given colour (a "#rrggbb" string).
function mark(text, query, color) {
    const plain = x => x.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;")
    const typed = wordsOf(query).map(w => w.replace(/[.*+?^${}()|[\]\\]/g, "\\$&")).sort((a, b) => b.length - a.length)
    if (!typed.length) return plain(String(text))
    // split() with a group keeps what was found: every second piece
    return String(text).split(new RegExp("((?:" + typed.join("|") + ")+)", "i")).map((piece, i) => i % 2 ? `<font color="${color}"><b>${plain(piece)}</b></font>` : plain(piece)).join("")
}
