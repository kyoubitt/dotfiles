import QtQuick
import QtTest
import "../../modules/sessionScreen"

// Run from quickshell/umbra:
//   QT_QPA_PLATFORM=offscreen qmltestrunner -input scripts/tests/tst_exitfx.qml -import scripts/tests/stubs
Item {
    id: top
    width: 1280; height: 720
    Component { id: comp; ExitFx { anchors.fill: parent } }
    SignalSpy { id: fireSpy; signalName: "fire" }
    SignalSpy { id: doneSpy; signalName: "finished" }

    TestCase {
        name: "ExitFx"
        when: windowShown
        property var fx
        readonly property var kinds: ["logout", "sleep", "restart", "off"]
        function init() {
            fx = createTemporaryObject(comp, top)
            fireSpy.target = fx; fireSpy.clear(); doneSpy.target = fx; doneSpy.clear()
        }
        function test_idle_draws_nothing() { compare(fx.t, -1); verify(!fx.visible); verify(!fx.covered) }
        function test_the_command_goes_out_once_and_soon() {
            for (const k of kinds) {
                fireSpy.clear(); const t0 = Date.now()
                fx.begin(k, "#f2766d")
                tryVerify(() => fireSpy.count === 1, 2600); verify(Date.now() - t0 < (k === "sleep" ? 2250 : 1200), k + " took " + (Date.now() - t0))
                wait(120); compare(fireSpy.count, 1)
            }
        }
        function test_starts_open_and_is_shut_before_the_command() {
            for (const k of kinds) {
                fx.begin(k, "#f2766d"); fx.seek(0); compare(fx.close, 0, k); compare(fx.after, 0, k)
                fx.seek(fx.closeMs); fuzzyCompare(fx.close, 1, 0.001); verify(fx.closeMs + 60 <= fx.fireAt, k)
                fx.seek(fx.fireAt); verify(fx.covered, k)
            }
        }
        // the screen shows its last picture again on waking
        function test_all_is_dark_before_sleep() {
            fx.begin("sleep", "#f2766d"); fx.seek(1500); verify(fx.say === 1 && fx.out === 0); fx.seek(fx.fireAt - 30); compare(fx.out, 1); verify(fx.covered)
        }
        function test_the_words() {
            fx.begin("sleep", "#f2766d"); compare(fx.words, "Bye for now"); fx.seek(fx.fireAt + 100); fx.wakeNow(); compare(fx.words, "Welcome back")
            fx.begin("off", "#f2766d"); compare(fx.words, "Bye")
        }
        function test_ends_with_the_ring_plymouth_starts_with() {
            for (const k of kinds) { fx.begin(k, "#f2766d"); fx.seek(fx.fireAt + 900); compare(fx.moon, k === "sleep" ? 0 : 1, k) }
        }
        function test_the_desktop_comes_back() {
            fx.begin("sleep", "#f2766d"); fx.seek(fx.fireAt + 100); fx.wakeNow()
            tryVerify(() => doneSpy.count === 1, 2200); verify(!fx.running)
        }
    }
}
