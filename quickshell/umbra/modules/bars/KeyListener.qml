import QtQuick
import Quickshell
import Quickshell.Io

// Keys that niri hands on, one word each: `umbra-key switcher next` ends up in pressed("next") here. They come through a
// FIFO in a millisecond or two, where a `qs ipc` call takes close to a tenth of a second. The plugin listens itself; without it
// `cat` does, which ends when a writer closes and then starts again, and goes when the shell goes.
Item {
    id: root
    required property string name
    signal pressed(word: string)
    property var plug: null
    visible: false
    Component.onCompleted: {
        if (Quickshell.env("UMBRA_WINDOWS") === "1") {
            const c = Qt.createComponent("KeyPlug.qml")
            if (c.status === Component.Ready) plug = c.createObject(root, { name: "umbra-" + name })
        }
        if (plug) plug.pressed.connect(w => root.pressed(w)); else pipe.running = true
    }
    Process {
        id: pipe
        command: ["sh", "-c", "f=\"$XDG_RUNTIME_DIR/umbra-$1\"; pkill -f \"^cat $f\\$\" 2>/dev/null; [ -p \"$f\" ] || { rm -f \"$f\"; mkfifo -m 600 \"$f\"; }; exec setpriv --pdeathsig TERM cat \"$f\"", "sh", root.name]
        stdout: SplitParser { onRead: line => { const w = line.trim(); if (w !== "") root.pressed(w) } }
        onExited: again.start()
    }
    Timer { id: again; interval: 2; onTriggered: pipe.running = true }
}
