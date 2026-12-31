.pragma library
// steps: [name, what]. A step that gives false is tried again until it works, until nothing has moved for 40 seconds.
const press = name => [`press "${name}"`, h => { const b = h.button(name); if (!b) return false; h.click(b) }]
const see = text => [`see "${text}"`, h => h.says(text)]
const at = (page, sheet) => [`page ${page} ${sheet ?? ""}`, (h, a) => a.page === page && (sheet === undefined || a.sheet === sheet)]
const photo = name => [`photo ${name}`, h => h.photo(name)]
const wait = ms => ["wait", h => Date.now() - h.since > ms]
const run = cmd => [cmd, h => h.run(cmd)]
const type = text => ["type", h => h.type(text)]
const key = (k, n) => ["key", h => { for (let i = 0; i < (n ?? 1); i++) h.key(k) }]
const is = (name, f) => [name, (h, a, l) => !!f(a, l, h)]
const shot = name => [wait(420), photo(name)]
const password = [at("eclipse", "password"), wait(300), type("right-password")]
const toReview = [at("welcome"), press("Install"), at("check"), see("Ready to go"), press("Continue"), at("choose"), press("Continue"), at("review"), see("Free")]
var steps = {
    // everything once, with pictures
    tour: [at("welcome"), is("knows the packages", a => a.packages.length > 50), ...shot("1-welcome"), press("Install"), see("Ready to go"), ...shot("2-check"), press("Continue"), ...shot("3-choose"), press("Choose which"), ...shot("3-extras"), press("fastfetch"), is("it is off", a => a.off.fastfetch), press("Done"),
        press("Continue"), see("Free"), is("counted", a => !a.coming.some(p => p.name === "fastfetch")), ...shot("4-review"), press("Install"), at("eclipse", "password"), ...shot("5-password"), type("right-password"), press("Continue"),
        is("installing", a => a.step === "optional_packages" && a.recent.length === 3), ...shot("6-eclipse"), press("Details"), ...shot("6-details"), press("Hide"), press("Choose your settings meanwhile"), ...shot("7-settings"), press("Dark"), press("Frosted"), press("Next: wallpaper"), at("wallpaper"), ...shot("8-wallpaper"),
        press("Show my desktop"), at("eclipse"), ...shot("6-tour"), at("ending"), wait(1500), photo("9-hello-a"), wait(1000), photo("9-hello-b"), wait(1900), photo("9-hello-c"), see("Umbra is ready"), ...shot("9-desktop")]
}
Object.assign(steps, {
    ask: [...toReview, press("Install"), ...password, press("Continue"), is("taken", a => a.password.state === "ok")],
    // on to the last page before the first count is done: it has to count again, not wait for ever
    early: [at("welcome"), ["at once", (h, a) => { a.plan(); a.plan(); a.checks = [{ state: "ok" }]; a.page = "review"; a.toggle(["cava"], false); a.plan() }], is("counted", a => a.sizes && !a.planning && a.packages.length > 50), press("Install"), at("eclipse", "password")],
    // no mouse at all: Tab, arrows, Enter
    keyboard: [at("welcome"), is("ready", a => a.packages.length > 50), wait(400), key(Qt.Key_Return), see("Ready to go"), wait(400), key(Qt.Key_Return), at("choose"), wait(400), key(Qt.Key_Tab), photo("tab"), key(Qt.Key_Return, 1), is("a tab goes somewhere else", (a, l) => l.keys),
        ["to the end by keys", (h, a) => { if (a.page === "review") return true; if (a.page !== "choose") a.page = "choose"; const b = h.button("Continue"); if (b?.activeFocus) h.key(Qt.Key_Return); else h.key(Qt.Key_Tab); return false }], see("Space"), is("counted", a => a.sizes && !a.planning), wait(400), key(Qt.Key_Return),
        ...password, key(Qt.Key_Return), is("goes on", a => a.password.state === "ok"), wait(400), key(Qt.Key_Return), at("settings"), wait(400), key(Qt.Key_Return), at("wallpaper"), wait(400), key(Qt.Key_Right, 3), key(Qt.Key_Left), is("arrows move it", (a, l) => l.wall === 2), key(Qt.Key_Return), at("ending"), wait(300), key(Qt.Key_Space), see("Umbra is ready"), ...shot("end"),
        run("grep -q ember-clouds ~/.config/umbra-shell/config.json && echo yes > /mnt/fake/kept")],
    wrong: [...toReview, press("Install"), at("eclipse", "password"), wait(300), type("nope"), press("Continue"), see("not right"), ...shot("once"), type("nope"), press("Continue"), see("locks your account"), ...shot("twice"), press("Cancel"), at("review", ""), see("Nothing was changed"), ...shot("back"), press("Install"), ...password, press("Continue"), is("goes on", a => a.step === "required_packages")],
    locked: [...toReview, press("Install"), at("eclipse", "password"), wait(300), type("a"), press("Continue"), see("not right"), type("b"), press("Continue"), see("locks your account"), type("c"), press("Continue"), see("locked"), ...shot("locked"), press("Stop"), at("welcome"), press("Install"), see("One thing to fix"), ...shot("check")],
    offline: [run(": > /mnt/fake/offline"), press("Install"), see("One thing to fix"), ...shot("check"), run("rm /mnt/fake/offline"), press("Check again"), see("Ready to go"), press("Continue")],
    required: [run("echo niri > /mnt/fake/broken"), ...toReview, press("Install"), ...password, press("Continue"), see("can't go on yet"), ...shot("problem"), press("Open log"), at("eclipse", "details"), wait(300), press("Hide"), see("can't go on yet"), run(": > /mnt/fake/broken"), press("Try again"), is("goes on", a => a.step === "optional_packages")],
    optional: [run("echo cava > /mnt/fake/broken"), ...toReview, press("Install"), ...password, press("Continue"), see("cava"), ...shot("card"), press("Choose your settings meanwhile"), at("settings"), press("Next: wallpaper"), press("Show my desktop"), at("ending"), see("What didn't work"), ...shot("end"), run(": > /mnt/fake/broken"), press("Try again"), ...password, press("Continue"), at("ending"), see("Umbra is up to date"), is("solved", a => a.warnings.length === 0), ...shot("solved")],
    closing: [...toReview, press("Install"), ...password, press("Continue"), is("busy", a => a.recent.length > 1), ["close the window", h => { h.win.close() }], at("eclipse", "close"), ...shot("ask"), press("Keep installing"), at("eclipse", ""), wait(300), ["close the window", h => { h.win.close() }], at("eclipse", "close"), run("echo ok > /mnt/fake/result"), press("Stop and close"), is("stopping", a => a.stopping), wait(60000)],
    // stopped, and opened again: everything from before counts
    carry: [...toReview, press("Install"), ...password, press("Continue"), is("busy", a => a.step === "optional_packages"), ["stop", (h, a) => { a.stopIt() }], at("welcome"), see("cut off"), ...shot("welcome"), press("Carry on"), see("Ready to go"), press("Carry on"), ...password, press("Continue"), is("on to the apps", a => a.step === "optional_packages"), press("Choose your settings meanwhile"), press("Next: wallpaper"), press("Show my desktop"), at("ending")],
    update: [run(": > /mnt/fake/nopass; bash /mnt/umbra/install.sh --yes < /dev/null > /dev/null 2>&1; rm /mnt/fake/nopass; : > /mnt/fake/calls"), ["look again", (h, a) => { a.plan() }], see("Update or repair"), ...shot("welcome"), press("Update or repair"), see("Ready to go"), press("Continue"), at("review"), see("Free"), ...shot("review"), press("Update"), ...password, press("Continue"), at("ending"), see("up to date"), ...shot("end")],
    restore: [run(": > /mnt/fake/nopass; bash /mnt/umbra/install.sh --yes < /dev/null > /dev/null 2>&1; rm /mnt/fake/nopass; echo /usr/bin/fish > /mnt/fake/shell"), ["look again", (h, a) => { a.plan() }], press("Restore my old configs"), at("restore"), is("one backup", a => a.backups.length === 1), ...shot("list"), ["open it", h => { const b = h.items().reverse().find(i => i.act !== undefined && i.width === 800); if (!b) return false; h.click(b) }], see("~/.config/niri"), ...shot("shown"), press("Put these back"), at("restore", "password"), wait(300), type("right-password"), press("Continue"), see("are back"), ...shot("back"), run("grep -q mine ~/.config/niri/config.kdl || echo 'not back' > /mnt/fake/wrong")],
    still: [run("echo false > /mnt/fake/animations"), ["look again", (h, a) => { a.plan() }], is("nothing moves", (a, l) => l.still && l.ms === 0), ...toReview.slice(1), press("Install"), ...password, press("Continue"), press("Choose your settings meanwhile"), press("Next: wallpaper"), press("Show my desktop"), at("ending"), wait(200), photo("word"), see("Umbra is ready"), photo("end")]
})
