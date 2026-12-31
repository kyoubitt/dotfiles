pragma Singleton

import QtQuick
import Quickshell

// What is open right now, and the few words the parts of the shell pass each other.
Singleton {
    property bool searchOpen: false
    property bool settingsOpen: false
    property bool sessionOpen: false
    property var barPopup: null             // { kind, x, ... }: set by who opens it, drawn by BarPopupHost
    property bool screenLocked: false
    property bool sleeping: false           // the power menu has put the computer to sleep and it has not woken up yet
    property var focusedScreen: null
    property int musicRequest: 0            // Orbit is opened from inside the shell, not by starting another process
    // the media keys: play, pause, next or previous, and that one was pressed
    property string osdMediaAction: "play"
    property bool osdMediaOpen: false
}
