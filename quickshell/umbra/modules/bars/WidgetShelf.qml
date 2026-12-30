import QtQuick
import qs.services
import qs.modules.desktopWidgets

// Every desktop widget there is, small and real, under a search field. The ones on the desktop carry their name in the accent.
Item {
    id: root
    property var screenRef: null
    property bool live: visible
    property string chosen: ""
    readonly property bool typing: search.activeFocus
    signal picked(string name)
    signal escaped()
    function clear(): void { search.text = "" }
    function focusSearch(): void { search.forceActiveFocus() }
    readonly property var found: {
        const q = search.text.trim().toLowerCase()
        return WidgetRegistry.cards.filter(c => q === "" || c.title.toLowerCase().includes(q) || c.cat.toLowerCase().includes(q))
    }

    Rectangle {
        id: box
        width: parent.width; height: 42; radius: BarStyle.radiusMedium; color: BarStyle.card
        BarIcon { x: 14; anchors.verticalCenter: parent.verticalCenter; name: "search"; size: 18; color: BarStyle.subtext }
        BarText { x: 42; anchors.verticalCenter: parent.verticalCenter; visible: search.text === ""; text: "Search widgets"; color: BarStyle.subtext }
        TextInput {
            id: search
            x: 42; width: parent.width - 60; height: parent.height; verticalAlignment: TextInput.AlignVCenter
            color: BarStyle.text; font.family: BarStyle.displayFont; font.pixelSize: BarStyle.fontSize; clip: true
            selectionColor: BarStyle.accent; selectedTextColor: BarStyle.inkOnAccent
            onTextChanged: shelf.contentY = 0
            Keys.onEscapePressed: root.escaped()
        }
    }
    Flickable {
        id: shelf
        y: 56; width: parent.width; height: parent.height - y; clip: true
        contentHeight: rows.height; boundsBehavior: Flickable.StopAtBounds
        BarText { visible: root.found.length === 0; width: parent.width; topPadding: 24; horizontalAlignment: Text.AlignHCenter; text: "No widget is called that"; color: BarStyle.subtext }
        Column {
            id: rows
            width: parent.width; spacing: 14
            Repeater {
                model: root.live ? ["Tools", "Media", "Info", "Clocks", "Fun"].filter(c => root.found.some(f => f.cat === c)) : []
                delegate: Column {
                    id: kind
                    required property string modelData
                    width: rows.width; spacing: 6
                    BarText { text: kind.modelData; font.weight: Font.Bold; color: BarStyle.subtext }
                    Flow {
                        width: parent.width; spacing: 8
                        Repeater {
                            model: root.found.filter(f => f.cat === kind.modelData)
                            delegate: BarButton {
                                id: tile
                                required property var modelData
                                readonly property bool added: DesktopWidgets.enabled(modelData.name)
                                // only what is in sight is drawn
                                readonly property bool seen: { void shelf.contentY; void rows.height; const t = tile.mapToItem(rows, 0, 0).y - shelf.contentY; return t < shelf.height + 120 && t + height > -120 }
                                width: Math.floor((rows.width - 8) / 2); height: 146; radius: BarStyle.radiusMedium; tone: "plain"
                                onTapped: root.picked(tile.modelData.name)
                                Rectangle { anchors.fill: parent; radius: tile.radius; color: BarStyle.accentContainer; visible: root.chosen === tile.modelData.name }
                                Item {
                                    id: stage
                                    x: 10; y: 10; width: parent.width - 20; height: 96
                                    // the lyrics are only words: without a song there is nothing to see of them
                                    BarIcon { anchors.centerIn: parent; visible: tile.modelData.name === "lyrics" && !MprisController.isPlaying; name: "lyrics"; size: 40; color: BarStyle.subtext }
                                    Loader {
                                        active: tile.seen
                                        anchors.centerIn: parent
                                        scale: Math.min(1, stage.width / Math.max(1, width), stage.height / Math.max(1, height))
                                        sourceComponent: Component { CardView { name: tile.modelData.name; screenRef: root.screenRef; enabled: false } }
                                    }
                                }
                                Rectangle {
                                    anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 7 }
                                    width: label.implicitWidth + 20; height: 26; radius: BarStyle.radiusSmall; color: tile.added ? BarStyle.accent : "transparent"
                                    BarText { id: label; anchors.centerIn: parent; text: tile.modelData.title; color: tile.added ? BarStyle.inkOnAccent : BarStyle.text; font.weight: tile.added ? Font.Bold : Font.Medium }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
