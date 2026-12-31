import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.modules.common
import qs.services

// A translator, with translate-shell (`trans`) behind it. It translates a moment after you stop typing.
Item {
    id: root

    readonly property var saved: Config.options.language.translator
    readonly property string from: saved.sourceLanguage
    readonly property string into: saved.targetLanguage
    property string answer: ""
    property var languages: ["auto"]
    property string picking: ""             // "from" or "into" while the list of languages is open

    // Showing the tab puts the cursor in the input, so you can type straight away.
    onVisibleChanged: if (visible) Qt.callLater(() => input.forceActiveFocus())
    onFocusChanged: if (focus) input.forceActiveFocus()

    Timer { id: calm; interval: 300; onTriggered: { ask.running = false; if (input.text.trim() === "") root.answer = ""; else ask.running = true } }
    Process {
        id: ask
        command: ["trans", "-brief", "-no-bidi", "-source", root.from, "-target", root.into, "--", input.text.trim()]
        // one that was stopped for a newer text has said nothing
        stdout: StdioCollector { onStreamFinished: if (text.trim() !== "") root.answer = text.trim() }
    }
    Process {
        running: true
        command: ["trans", "-list-languages", "-no-bidi"]
        stdout: StdioCollector { onStreamFinished: root.languages = ["auto", ...text.split("\n").map(l => l.trim()).filter(l => l !== "" && l !== "auto").sort((a, b) => a.localeCompare(b))] }
    }

    // A language chip: tap to pick another.
    component LangChip: BarButton {
        id: chip
        property string label: ""
        Layout.fillWidth: true
        Layout.preferredHeight: 38
        radius: BarStyle.radiusSmall
        RowLayout {
            anchors { fill: parent; leftMargin: 12; rightMargin: 8 }
            spacing: 4
            BarText { Layout.fillWidth: true; text: chip.label; elide: Text.ElideRight; font.pixelSize: BarStyle.px(13); color: BarStyle.text }
            BarIcon { name: "expand_more"; size: 18; color: BarStyle.subtext }
        }
    }

    // A small icon button for the card footers.
    component FootButton: BarButton {
        id: act
        property string glyph: ""
        tone: "plain"
        Layout.preferredWidth: 32
        Layout.preferredHeight: 32
        radius: 10
        opacity: enabled ? 1 : 0.35
        BarIcon { anchors.centerIn: parent; name: act.glyph; size: 18; color: BarStyle.subtext }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 4
        spacing: 10

        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            LangChip {
                label: root.from === "auto" ? "Detect language" : root.from
                onTapped: root.picking = "from"
            }
            BarButton {
                Layout.preferredWidth: 38
                Layout.preferredHeight: 38
                tone: "plain"
                enabled: root.from !== "auto"
                opacity: enabled ? 1 : 0.35
                BarIcon { anchors.centerIn: parent; name: "swap_horiz"; size: 20; color: BarStyle.text }
                onTapped: {
                    const was = root.from
                    root.saved.sourceLanguage = root.into; root.saved.targetLanguage = was
                    if (root.answer !== "") input.text = root.answer
                    calm.restart()
                }
            }
            LangChip {
                label: root.into
                onTapped: root.picking = "into"
            }
        }

        // what you type
        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.preferredHeight: 100
            Layout.minimumHeight: 96
            radius: BarStyle.radiusMedium
            color: BarStyle.card
            border.width: 1
            border.color: input.activeFocus ? BarStyle.accent : BarStyle.edge
            Behavior on border.color { ColorAnimation { duration: BarStyle.motionFast } }
            MouseArea { anchors.fill: parent; cursorShape: Qt.IBeamCursor; onClicked: input.forceActiveFocus() }
            Flickable {
                id: inFlick
                anchors { left: parent.left; right: parent.right; top: parent.top; bottom: inFoot.top; margins: 14; bottomMargin: 2 }
                contentWidth: width
                contentHeight: input.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                TextArea.flickable: TextArea {
                    id: input
                    width: inFlick.width
                    padding: 0
                    background: null
                    wrapMode: TextEdit.Wrap
                    textFormat: TextEdit.PlainText
                    selectByMouse: true
                    color: BarStyle.text
                    selectionColor: BarStyle.accent
                    selectedTextColor: BarStyle.inkOnAccent
                    font.family: Appearance.face
                    font.pixelSize: BarStyle.px(14)
                    renderType: Text.NativeRendering
                    onTextChanged: calm.restart()
                    Keys.onEscapePressed: BarState.closeAll()
                }
            }
            BarText {
                visible: input.text.length === 0
                x: 14; y: 14
                text: "Type or paste text"
                font.pixelSize: BarStyle.px(14)
                color: BarStyle.subtext
                opacity: 0.8
            }
            RowLayout {
                id: inFoot
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 14; rightMargin: 6; bottomMargin: 6 }
                spacing: 2
                BarText { Layout.fillWidth: true; text: input.text.length > 0 ? input.text.length + " characters" : ""; font.pixelSize: BarStyle.px(11); color: BarStyle.subtext }
                FootButton { glyph: "content_paste"; onTapped: { input.text = Quickshell.clipboardText; input.forceActiveFocus() } }
                FootButton { glyph: "close"; enabled: input.text.length > 0; onTapped: { input.text = ""; input.forceActiveFocus() } }
            }
        }

        // what comes back
        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.preferredHeight: 100
            Layout.minimumHeight: 96
            radius: BarStyle.radiusMedium
            color: Qt.tint(BarStyle.card, Qt.rgba(BarStyle.accent.r, BarStyle.accent.g, BarStyle.accent.b, 0.10))
            Flickable {
                id: outFlick
                anchors { left: parent.left; right: parent.right; top: parent.top; bottom: outFoot.top; margins: 14; bottomMargin: 2 }
                contentWidth: width
                contentHeight: outputText.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                TextEdit {
                    id: outputText
                    width: outFlick.width
                    readOnly: true
                    selectByMouse: true
                    wrapMode: TextEdit.Wrap
                    text: root.answer
                    color: BarStyle.text
                    selectionColor: BarStyle.accent
                    selectedTextColor: BarStyle.inkOnAccent
                    font.family: Appearance.face
                    font.pixelSize: BarStyle.px(14)
                    renderType: Text.NativeRendering
                }
            }
            BarText {
                visible: outputText.text.length === 0
                x: 14; y: 14
                text: ask.running ? "Translating..." : "Translation"
                font.pixelSize: BarStyle.px(14)
                color: BarStyle.subtext
                opacity: 0.8
            }
            RowLayout {
                id: outFoot
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 14; rightMargin: 6; bottomMargin: 6 }
                spacing: 2
                BarText { Layout.fillWidth: true; text: ask.running && outputText.text.length > 0 ? "Translating..." : ""; font.pixelSize: BarStyle.px(11); color: BarStyle.subtext }
                FootButton { glyph: "content_copy"; enabled: outputText.text.trim().length > 0; onTapped: Quickshell.clipboardText = outputText.text }
                FootButton {
                    glyph: "travel_explore"
                    enabled: outputText.text.trim().length > 0
                    onTapped: {
                        const s = Config.options.search
                        Qt.openUrlExternally(s.engineBaseUrl + encodeURIComponent([root.answer, ...[...s.excludedSites].map(site => "-site:" + site)].join(" ")))
                    }
                }
            }
        }
    }

    // The language picker: type to filter, arrows and Enter to choose, Esc or a click outside to close.
    Loader {
        anchors.fill: parent
        active: root.picking !== ""
        z: 9999
        sourceComponent: Item {
            id: picker
            property string query: ""
            readonly property string current: root.picking === "into" ? root.into : root.from
            readonly property var shown: {
                const q = picker.query.trim().toLowerCase()
                return q === "" ? root.languages : root.languages.filter(l => l.toLowerCase().includes(q))
            }
            function pick(lang) {
                if (!lang) return
                if (root.picking === "into") root.saved.targetLanguage = lang; else root.saved.sourceLanguage = lang
                root.picking = ""
                calm.restart()
            }
            Component.onCompleted: search.forceActiveFocus()

            MouseArea { anchors.fill: parent; onClicked: root.picking = "" }
            Rectangle {
                anchors.fill: parent
                radius: BarStyle.radiusMedium
                color: Qt.rgba(0, 0, 0, 0.35)
                MouseArea { anchors.fill: parent; onClicked: root.picking = "" }
            }
            Rectangle {
                anchors.fill: parent
                anchors.margins: 6
                radius: BarStyle.radiusMedium
                color: BarStyle.surface
                MouseArea { anchors.fill: parent }
                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 12
                    spacing: 10
                    RowLayout {
                        Layout.fillWidth: true
                        BarText { Layout.fillWidth: true; text: root.picking === "into" ? "Translate to" : "Translate from"; font.pixelSize: BarStyle.px(15); font.weight: Font.DemiBold }
                        BarButton {
                            Layout.preferredWidth: 30; Layout.preferredHeight: 30
                            tone: "plain"; radius: 10
                            BarIcon { anchors.centerIn: parent; name: "close"; size: 18; color: BarStyle.subtext }
                            onTapped: root.picking = ""
                        }
                    }
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 40
                        radius: BarStyle.radiusSmall
                        color: BarStyle.card
                        border.width: 1
                        border.color: search.activeFocus ? BarStyle.accent : BarStyle.edge
                        Behavior on border.color { ColorAnimation { duration: BarStyle.motionFast } }
                        BarIcon { x: 12; anchors.verticalCenter: parent.verticalCenter; name: "search"; size: 18; color: BarStyle.subtext }
                        TextInput {
                            id: search
                            x: 38; width: parent.width - 38 - 12; height: parent.height
                            verticalAlignment: TextInput.AlignVCenter
                            color: BarStyle.text; selectionColor: BarStyle.accent; selectedTextColor: BarStyle.inkOnAccent
                            font.family: Appearance.face; font.pixelSize: BarStyle.px(13)
                            renderType: Text.NativeRendering
                            clip: true
                            onTextChanged: { picker.query = text; list.currentIndex = 0 }
                            Keys.onDownPressed: list.incrementCurrentIndex()
                            Keys.onUpPressed: list.decrementCurrentIndex()
                            Keys.onReturnPressed: picker.pick(picker.shown[list.currentIndex])
                            Keys.onEnterPressed: picker.pick(picker.shown[list.currentIndex])
                            Keys.onEscapePressed: root.picking = ""
                            BarText { visible: search.text.length === 0; anchors.verticalCenter: parent.verticalCenter; text: "Type a language"; font.pixelSize: BarStyle.px(13); color: BarStyle.subtext; opacity: 0.8 }
                        }
                    }
                    ListView {
                        id: list
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true
                        spacing: 2
                        boundsBehavior: Flickable.StopAtBounds
                        model: picker.shown
                        currentIndex: 0
                        highlightMoveDuration: 0
                        delegate: Rectangle {
                            required property int index
                            required property string modelData
                            readonly property bool isCurrent: modelData === picker.current
                            width: list.width
                            height: 38
                            radius: BarStyle.radiusSmall
                            color: isCurrent ? BarStyle.accentContainer : (ListView.isCurrentItem || rowMouse.containsMouse) ? BarStyle.hoverFill : "transparent"
                            BarText { anchors { left: parent.left; leftMargin: 12; right: tick.left; verticalCenter: parent.verticalCenter } text: modelData === "auto" ? "Detect language" : modelData; elide: Text.ElideRight; color: parent.isCurrent ? BarStyle.inkOnAccentContainer : BarStyle.text }
                            BarIcon { id: tick; visible: parent.isCurrent; anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter } name: "check"; size: 18; color: BarStyle.inkOnAccentContainer }
                            MouseArea { id: rowMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: picker.pick(modelData) }
                        }
                        BarText { visible: picker.shown.length === 0; anchors.centerIn: parent; text: "No match"; color: BarStyle.subtext }
                    }
                }
            }
        }
    }
}
