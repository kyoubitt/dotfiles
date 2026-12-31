import QtQuick
// One screen: 1280 by 720 in the middle of the window, there while App.page is its name. `first` gets the keyboard.
Item {
    id: page
    property string name
    property bool on: App.page === name
    property Item first: null
    width: 1280; height: 720
    opacity: on ? 1 : 0; visible: on || opacity > 0; enabled: on && App.sheet === ""
    Behavior on opacity { NumberAnimation { duration: Look.ms; easing.type: Easing.OutCubic } }
    function take(): void { if (on && App.sheet === "" && first) Qt.callLater(() => { if (page.on && page.first?.visible) page.first.forceActiveFocus() }) }
    onEnabledChanged: take()
    onFirstChanged: take()
    Connections { target: page.first; function onEnabledChanged() { page.take() } }
    Component.onCompleted: take()
}
