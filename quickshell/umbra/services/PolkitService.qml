pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common

// Asks for the password when a program wants more rights. Not every Quickshell is built with it, so the part that needs it
// is a file of its own, and where that does not work polkit-gnome does the job: there is always one.
Singleton {
    id: root

    property var agent: null
    readonly property bool available: agent !== null
    readonly property bool active: agent?.isActive ?? false
    readonly property var flow: agent?.flow ?? null
    readonly property bool interactionAvailable: agent?.asking ?? false
    signal refused()                        // a password that was not right
    Connections { target: root.agent; ignoreUnknownSignals: true; function onRefused(): void { root.refused() } }

    function submit(password: string): void { agent?.answer(password) }
    function cancel(): void { flow?.cancelAuthenticationRequest() }

    // two of them get in each other's way
    Process {
        running: Config.ready && (Config.options.modules?.polkit ?? true) && Quickshell.env("QS_DISABLE_POLKIT") !== "1"
        command: ["pidof", "-q", "polkit-gnome-authentication-agent-1", "lxqt-policykit-agent", "polkit-kde-authentication-agent-1", "mate-polkit"]
        onExited: code => { if (code !== 0) root.start() }
    }
    function start(): void {
        const part = Qt.createComponent("PolkitServiceImpl.qml")
        agent = part.status === Component.Ready ? part.createObject(root) : null
        if (agent) signing.start(); else instead()
    }
    Timer { id: signing; interval: 4000; onTriggered: if (!root.agent.isRegistered) root.instead() }
    function instead(): void {
        console.warn("[Polkit] not registered, starting polkit-gnome instead")
        Quickshell.execDetached(["/usr/lib/polkit-gnome/polkit-gnome-authentication-agent-1"])
    }
}
