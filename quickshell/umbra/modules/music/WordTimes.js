.pragma library
// The time of every word. NetEase has them for many songs ("yrc": [line start,length](word start,length,0)word ...), but
// its text is censored here and there, so only the times are taken and put on the words Orbit already has.

function plain(s) { return s.toLowerCase().replace(/[’']/g, "").replace(/[^a-z0-9*\u00c0-\uffff]/g, "") }

// [{ t, d, s }] in seconds, whole words
function read(raw) {
    const out = []
    for (const line of raw.split("\n")) {
        const head = /^\[(\d+),(\d+)\](.*)$/.exec(line)
        if (!head) continue
        const each = /\((\d+),(\d+),\d+\)([^(]*)/g
        let m, joined = false
        while ((m = each.exec(head[3])) !== null) {
            const t = parseInt(m[1]) / 1000, d = parseInt(m[2]) / 1000, s = m[3]
            if (s.trim() === "") { joined = false; continue }
            if (joined && !/^\s/.test(s)) { const w = out[out.length - 1]; w.s += s.trim(); w.d = t + d - w.t }
            else out.push({ t: t, d: d, s: s.trim() })
            joined = !/\s$/.test(s)
        }
    }
    return out.filter(w => plain(w.s) !== "")
}

function same(a, b) {
    if (a === b) return true
    if (b.indexOf("*") < 0 || a.length !== b.length) return false
    for (let i = 0; i < a.length; i++) if (b[i] !== "*" && a[i] !== b[i]) return false
    return true
}

// `lines` [{ t, s }] with the times of `words` put on them, or null when they don't belong to this recording
function put(lines, words) {
    const mine = []
    lines.forEach((l, i) => { for (const s of l.s.split(/\s+/)) if (plain(s) !== "") mine.push({ line: i, s: plain(s), from: l.t - 3, to: (i + 1 < lines.length ? lines[i + 1].t : l.t + 8) + 3 }) })
    const n = mine.length, m = words.length
    if (n < 8 || m < 8 || n > 3000 || m > 3000) return null
    words = words.slice().sort((a, b) => a.t - b.t)
    const theirs = words.map(w => plain(w.s))
    // the longest run of equal words in the same order. Only words near the time of a line can belong to it, so only
    // those are compared: before `lo` nothing changes any more, after `hi` the row below is still right.
    const wide = m + 1, best = new Int32Array((n + 1) * wide), lo = new Int32Array(n + 1), hi = new Int32Array(n + 1)
    for (let i = 0, a = 0, b = 0; i < n; i++) {
        while (a < m && words[a].t < mine[i].from) a++
        while (b < m && words[b].t <= mine[i].to) b++
        lo[i] = a; hi[i] = b
    }
    const at_ = (i, j) => best[i * wide + Math.max(j, lo[i])]
    lo[n] = 0
    for (let i = n - 1; i >= 0; i--) {
        for (let j = hi[i]; j < Math.min(m, lo[i + 1]); j++) best[i * wide + j] = at_(i + 1, j)
        const from = Math.max(hi[i], lo[i + 1])
        best.set(best.subarray((i + 1) * wide + from, (i + 2) * wide), i * wide + from)
        for (let j = hi[i] - 1; j >= lo[i]; j--) {
            let v = Math.max(at_(i + 1, j), best[i * wide + j + 1])
            if (same(mine[i].s, theirs[j])) v = Math.max(v, at_(i + 1, j + 1) + 1)
            best[i * wide + j] = v
        }
    }
    if (at_(0, 0) < n * 0.6) return null
    const firsts = []
    for (let i = 0, j = 0; i < n && j < m;) {
        if (j < lo[i]) { j = lo[i]; continue }
        if (j < hi[i] && same(mine[i].s, theirs[j]) && at_(i, j) === at_(i + 1, j + 1) + 1) {
            mine[i].t = words[j].t; mine[i].d = words[j].d
            if (i === 0 || mine[i - 1].line !== mine[i].line) firsts.push(words[j].t - lines[mine[i].line].t)
            i++; j++
        } else if (at_(i + 1, j) >= at_(i, j + 1)) i++; else j++
    }
    // another recording of the song: its lines begin somewhere else
    firsts.sort((a, b) => a - b)
    const mid = firsts[Math.floor(firsts.length / 2)] ?? 9
    if (Math.abs(mid) > 1.2 || firsts.filter(x => Math.abs(x - mid) < 1).length < firsts.length * 0.7) return null
    let at = 0
    return lines.map((l, i) => {
        const w = []
        while (at < n && mine[at].line === i) w.push(mine[at++])
        const known = w.filter(x => x.t !== undefined).length
        if (known === 0 || known < w.length * 0.5) return { t: l.t, s: l.s }
        // words without a time share the room between their neighbours
        for (let a = 0; a < w.length; a++) {
            if (w[a].t !== undefined) continue
            let b = a; while (b < w.length && w[b].t === undefined) b++
            const size = w.slice(a, b).reduce((k, x) => k + x.s.length + 2, 0)
            const from = a > 0 ? w[a - 1].t + w[a - 1].d : Math.max(0, w[b].t - size * 0.06), to = b < w.length ? w[b].t : from + size * 0.06
            let t = from
            for (let k = a; k < b; k++) { w[k].t = t; w[k].d = Math.max(0.05, (to - from) * (w[k].s.length + 2) / size); t += w[k].d }
        }
        // one entry for every word as written (a lone dash or note goes with the word before it)
        let k = 0, last = w[0]
        const all = l.s.split(/\s+/).filter(s => s !== "").map(s => { if (plain(s) !== "") last = w[k++]; return { t: Math.round(last.t * 1000) / 1000, d: Math.round(last.d * 1000) / 1000 } })
        for (let a = 1; a < all.length; a++) all[a].t = Math.max(all[a].t, all[a - 1].t)
        return { t: all[0].t, s: l.s, w: all }
    }).sort((a, b) => a.t - b.t)
}
