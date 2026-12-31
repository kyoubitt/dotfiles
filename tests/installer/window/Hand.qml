import QtQuick
import QtTest
import Quickshell
import Quickshell.Io
import "play.js" as Play
// Plays somebody at the window, with real clicks and keys. $UMBRA_PLAY names the steps in play.js.
Item {
    id: hand
    required property Window win
    property var steps: []
    property int at: 0
    property real since: 0
    property bool busy: false
    property bool acting: false
    // stuck is when nothing moves any more, not when a busy computer takes longer
    property real moved: 0
    readonly property string progress: App.step + App.count + App.says + App.done
    onProgressChanged: moved = Date.now()
    TestEvent { id: ev }
    function all(item: var, out: var): var { for (const c of item.children) { if (!c.visible || c.opacity < 0.05) continue; out.push(c); all(c, out) } return out }
    function items(): var { return all(win.contentItem, []) }
    // buttons go by the words on them
    function button(name: string): var { return items().reverse().find(i => i.act !== undefined && i.enabled && (i.label === name || i.Accessible.name === name)) }
    function says(t: string): bool { return items().some(i => typeof i.text === "string" && i.text.includes(t)) }
    function click(i: var): void { ev.mouseClick(i, i.width / 2, i.height / 2, Qt.LeftButton, Qt.NoModifier, -1) }
    function key(k: int): void { ev.keyClick(k, Qt.NoModifier, -1) }
    function type(t: string): void { for (const c of t) ev.keyClickChar(c, Qt.NoModifier, -1) }
    function end(code: int, why: string): void { result.setText(why + "\n"); shut.start() }
    FileView { id: result; path: "/mnt/fake/result"; blockWrites: true; printErrors: false }
    Timer { id: shut; interval: 50; onTriggered: { App.running = false; App.quit() } }
    Process { id: sh; property var then: null; onExited: { const t = then; then = null; hand.busy = false } }
    function run(cmd: string): void { busy = true; sh.command = ["bash", "-c", cmd]; sh.running = true }
    function photo(name: string): void { busy = true; win.contentItem.grabToImage(r => { r.saveToFile("/mnt/fake/" + name + ".png"); hand.busy = false }) }
    Component.onCompleted: { steps = Play.steps[Quickshell.env("UMBRA_PLAY")]; since = Date.now() }
    Timer {
        interval: 60; repeat: true; running: true
        onTriggered: {
            if (hand.busy || hand.acting) return     // a key press lets other events through, this timer too
            const s = hand.steps[hand.at]
            if (!s) { stop(); hand.end(0, "ok"); return }
            let done = false
            hand.acting = true
            try { done = s[1](hand, App, Look) !== false; hand.acting = false } catch (e) { stop(); hand.end(1, "step " + s[0] + ": " + e); return }
            if (done) { hand.at++; hand.since = Date.now() }
            else if (Date.now() - Math.max(hand.since, hand.moved) > 40000) { stop(); hand.photo("stuck"); hand.busy = false; Qt.callLater(() => {}); late.why = `stuck at ${s[0]} (page ${App.page}, sheet ${App.sheet}, step ${App.step}, planning ${App.planning}, sizes ${JSON.stringify(App.sizes)}, packages ${App.packages.length}, about ${JSON.stringify(App.about)}, keyboard on ${hand.win.activeFocusItem?.label ?? hand.win.activeFocusItem})`; late.start(); Quickshell.execDetached(["sh", "-c", "ps -eo pid,ppid,stat,wchan:22,etimes,args --forest > /mnt/fake/processes"]) }
        }
    }
    Timer { id: late; property string why; interval: 800; onTriggered: hand.end(1, why) }
}
