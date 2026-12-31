pragma Singleton

import Quickshell
import Quickshell.Io

// Whose computer this is, and what runs on it.
Singleton {
    readonly property string username: Quickshell.env("USER") || "user"
    readonly property string displayName: username
    readonly property string distroId: release.text().match(/^ID="?([^"\n]+)/m)?.[1] ?? "linux"
    FileView { id: release; path: "/etc/os-release"; blockLoading: true }
}
