import QtQml
import "../quickshell/umbra/services/DayLogic.js" as Day
import "../quickshell/umbra/services/PhoneLogic.js" as Phone

// The decisions behind Settings > Extras, without a shell: QT_QPA_PLATFORM=offscreen qml6 tests/extras.qml
QtObject {
    property int bad: 0
    function is(what, got, want) { if (JSON.stringify(got) !== JSON.stringify(want)) { bad++; console.warn("WRONG", what, JSON.stringify(got), "should be", JSON.stringify(want)) } }
    Component.onCompleted: {
        const at = t => new Date("2026-12-29T" + t + ":00").getTime(), b = Day.borders("08:00 AM", "04:00 PM")       // 08:00 10:40 14:30 16:30
        is("times", ["07:41 AM", "12:05 AM", "12:05 PM", "16:05", "--:--", "No sunrise", "25:00", undefined].map(Day.minutes), [461, 5, 725, 965, -1, -1, -1, -1])
        is("borders", b, { known: true, morning: 480, day: 640, evening: 870, night: 990 })
        is("no weather", Day.borders("--:--", "--:--"), { known: false, morning: 420, day: 600, evening: 990, night: 1110 })
        for (const s of [["11:00", "13:00"], ["03:10", "23:50"], ["08:00", "09:00"]]) { const x = Day.borders(...s); is("in order " + s, x.morning < x.day && x.day < x.evening && x.evening < x.night && x.night < x.morning + 1440, true) }
        is("parts", ["00:10", "07:59", "08:00", "10:39", "10:40", "14:30", "16:29", "16:30", "23:59"].map(t => Day.part(at(t), b).slot), ["night", "night", "morning", "morning", "day", "evening", "evening", "night", "night"])
        is("the next border", new Date(Day.part(at("16:31"), b).next).toString(), new Date("2026-12-30T08:00:00").toString())
        is("night after midnight", Day.part(at("00:10"), Day.borders("03:10", "23:50")).slot, "evening")
        const want = { morning: "/m", day: "/d", evening: "", night: "/n" }, n = t => Day.part(at(t), b).n, act = (t, st, blocked, w) => Day.decide(at(t), b, w ?? want, st, blocked ?? false).act
        is("first time", act("09:00", {}), "go")
        is("restart", act("09:30", { done: n("09:00"), from: "/m" }), "none")
        is("border", act("10:40", { done: n("09:00"), from: "/m" }), "go")
        is("locked", act("10:40", { done: n("09:00"), from: "/m" }, true), "wait")
        is("nothing picked", act("14:30", { done: n("11:00"), from: "/d" }), "skip")
        is("slept two borders", Day.decide(at("17:00"), b, want, { done: n("09:00"), from: "/m" }, false).slot, "night")
        is("the sun slips back", act("10:39", { done: n("10:41"), from: "/d" }), "none")
        is("clock put back", act("08:30", { done: n("16:31"), from: "/n" }), "go")
        is("new picture for now", act("09:30", { done: n("09:00"), from: "/m" }, false, { morning: "/other" }), "go")
        const f = ["a", "b", "c"]; let seen = [], cur = "", out = []
        for (let i = 0; i < 9; i++) { const p = Day.pick(f, seen, cur, Math.random()); if (p.path === cur) is("twice in a row", p.path, "another"); out.push(p.path); cur = p.path; seen = p.seen }
        for (let i = 0; i < 9; i += 3) is("each once per round", out.slice(i, i + 3).sort(), f)
        is("one picture", Day.pick(["a"], ["a"], "a", 0.9).path, "a"); is("empty", Day.pick([], [], "a", 0.9).path, "")

        is("garbage", ["", "nope", "[]", "{}", "{\"data\":5}"].map(Phone.body), [null, null, null, null, null])
        is("ids", ["abc_1-2", "../x", "a b", "", 5, "a/b"].map(Phone.goodId), [true, false, false, false, false, false])
        is("names", Phone.clean("<b>Al\u202eex</b>\n\u0007 phone", 40), "<b>Al ex</b> phone")
        is("long name", Phone.clean("x".repeat(500), 40).length, 40)
        is("odd device", [Phone.device("a", null), Phone.device("a", []), Phone.device("a", { name: { data: 7 } }).name], [null, null, "Phone"])
        is("odd battery", [Phone.battery({ charge: { data: 900 } }).charge, Phone.battery(null).charge, Phone.battery({ charge: { data: 80 }, hasBattery: { data: false } }).charge], [-1, -1, -1])
        is("signals", [Phone.heard("x"), Phone.heard("{}"), Phone.heard(JSON.stringify({ type: "signal", member: "notificationPosted" })), Phone.heard(JSON.stringify({ type: "signal", member: "refreshed", interface: "org.kde.kdeconnect.device.battery", path: "/modules/kdeconnect/devices/ab/battery", payload: { data: [true, 40] } }))],
            [null, null, null, { what: "battery", id: "ab", charge: 40, charging: true }])
        const routes = [{ dst: "default", dev: "tun0", metric: 1 }, { dst: "10.9.0.0/24", dev: "tun0", scope: "link" }, { dst: "172.17.0.0/16", dev: "docker0", scope: "link" }, { dst: "default", gateway: "10.1.2.1", dev: "wlan0", metric: 600 }, { dst: "10.1.2.0/23", dev: "wlan0", scope: "link" }]
        is("network", [Phone.network(JSON.stringify(routes)), Phone.network("[]"), Phone.network("oops"), Phone.network("[{\"dst\":\"default\",\"gateway\":\"1\",\"dev\":\"a\"},{\"dst\":\"$(x)/2\",\"dev\":\"a\",\"scope\":\"link\"}]")], ["10.1.2.0/23", "", "", ""])
        is("firewall", Phone.firewall("10.1.2.0/23"), "sudo ufw allow from 10.1.2.0/23 to any port 1714:1764 proto tcp && sudo ufw allow from 10.1.2.0/23 to any port 1714:1764 proto udp")
        is("address", Phone.url("/a b/100% #1'.png"), "file:///a%20b/100%25%20%231'.png")
        console.warn(bad === 0 ? "all right" : bad + " wrong"); Qt.exit(bad === 0 ? 0 : 1)
    }
}
