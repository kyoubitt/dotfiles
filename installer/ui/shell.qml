//@ pragma Env QT_QUICK_CONTROLS_STYLE=Basic
import QtQuick
import Quickshell
import Quickshell.Io

// The installer: starts with ./setup.sh. What each file here does is in installer/README.md.
ShellRoot {
    Installer {}
}
