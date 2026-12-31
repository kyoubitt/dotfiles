import QtQuick
import Quickshell.Services.Polkit

// The part of PolkitService that needs Quickshell's polkit module.
PolkitAgent {
    id: root
    property bool asking: false             // it waits for a password
    signal refused()
    function answer(password: string): void { asking = false; flow?.submit(password) }
    onAuthenticationRequestStarted: asking = true
    readonly property Connections watch: Connections {
        target: root.flow
        function onAuthenticationFailed(): void { root.asking = true; root.refused() }
    }
}
