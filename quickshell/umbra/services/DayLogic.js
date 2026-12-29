.pragma library

// Wallpapers by time of day: which part of the day it is, and whether the picture should change. Nothing here looks at
// the clock, the disk or the screen, so every case can be tried out (tests/daylogic.qml).
var slots = ["morning", "day", "evening", "night"]
var fixed = { rise: 7 * 60, set: 18 * 60 }          // without a weather report

// "07:41 AM" or "16:05" in minutes; -1 for "--:--" or "No sunrise"
function minutes(text) {
    const m = /^\s*(\d{1,2}):(\d\d)\s*([AP]M)?\s*$/i.exec(String(text ?? ""))
    if (!m) return -1
    let h = Number(m[1])
    if (m[3]) h = h % 12 + (/p/i.test(m[3]) ? 12 : 0)
    return h < 24 && Number(m[2]) < 60 ? h * 60 + Number(m[2]) : -1
}

// When each part begins, in minutes of the day. Night may be past 1440 where the sun sets that late.
function borders(sunrise, sunset) {
    let r = minutes(sunrise), s = minutes(sunset)
    const known = r >= 0 && s >= 0 && s - r >= 60
    if (!known) { r = fixed.rise; s = fixed.set }
    const len = s - r
    return { known: known, morning: r, day: Math.round(r + Math.min(180, len / 3)), evening: Math.round(s - Math.min(90, len / 4)), night: s + 30 }
}

// The part `now` (ms) is in: its slot, a number that grows with every border, when it began and when the next one does.
function part(now, b) {
    const d = new Date(now), marks = []
    for (let k = -1; k <= 1; k++) slots.forEach((s, i) => {
        const base = new Date(d.getFullYear(), d.getMonth(), d.getDate() + k)
        marks.push({ slot: s, n: Math.round(Date.UTC(base.getFullYear(), base.getMonth(), base.getDate()) / 86400000) * 4 + i,
            at: new Date(base.getFullYear(), base.getMonth(), base.getDate(), 0, b[s]).getTime() })
    })
    let i = marks.length - 1
    while (i > 0 && marks[i].at > now) i--
    return { slot: marks[i].slot, n: marks[i].n, since: marks[i].at, next: (marks[i + 1] ?? marks[i]).at }
}

// What to do now. want: the picture or folder per slot. state: { done: the part last seen to, from: what was picked for it }.
//   "none"  nothing: seen to already, or a picture was picked by hand since the last border
//   "skip"  a new part without a picture: remember it, leave the wallpaper
//   "wait"  it should change, but not while locked, recording or playing
//   "go"    change it
function decide(now, b, want, state, blocked) {
    const p = part(now, b), from = String(want[p.slot] ?? ""), done = state.done ?? 0
    // the sun moves a little every day: a border that slips back past `now` must not undo the change it just made
    const slipped = done === p.n + 1 && p.next - now < 45 * 60000
    const changed = done !== p.n ? !slipped : from !== (state.from ?? "")
    return { slot: p.slot, n: p.n, next: p.next, from: from, act: !changed ? "none" : from === "" ? "skip" : blocked ? "wait" : "go" }
}

// One of `files`, not seen since every other one had its turn, and not the one on screen. rnd: 0 to 1.
function pick(files, seen, current, rnd) {
    if (files.length === 0) return { path: "", seen: seen }
    let left = files.filter(f => !seen.includes(f) && f !== current), kept = seen.filter(f => files.includes(f))
    if (left.length === 0) { left = files.filter(f => f !== current); kept = [] }
    if (left.length === 0) left = files
    const path = left[Math.min(left.length - 1, Math.floor(rnd * left.length))]
    return { path: path, seen: kept.concat([path]).slice(-500) }
}
