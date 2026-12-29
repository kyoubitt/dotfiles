pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Bluetooth
import Quickshell.Widgets
import qs
import qs.modules.common
import qs.modules.lockScreen
import qs.modules.settings
import qs.services

// One row of Settings and every kind of control it can have (`spec.t`): it reads and writes one saved value, so a change
// shows at once. The page list is SettingsPages.
SettingsRow {
    id: row
    required property var modelData
    required property int index
    property var app                       // the Settings window
    property var view
    property int pageIndex: 0
    property int groupIndex: 0
    property int count: 1
    readonly property var spec: modelData
    readonly property var saved: Config.getNestedValue(spec.path, spec.def)
    // an old name for a choice counts as the usual one
    readonly property var value: spec.t === "choice" && !(spec.opts ?? []).some(o => (typeof o === "object" ? o.v : o) === saved) ? spec.def : saved
    readonly property bool block: ["list", "profiles", "binds", "cards", "swatches", "overview", "user", "wallpaper", "fingerprint", "themes", "flags", "lookpreview", "looktiles", "locktiles", "readertiles", "changed"].includes(spec.t)
    rowId: "p" + pageIndex + "g" + groupIndex + "r" + index
    registry: view.rows
    highlightId: view.highlightId
    title: ["overview", "user", "fingerprint", "lookpreview", "changed"].includes(spec.t) ? "" : spec.label
    icon: spec.t === "overview" || spec.t === "user" ? "" : (spec.icon ?? "")
    hint: spec.t === "overview" ? "" : (spec.hint ?? "")
    stacked: block || !!spec.art || (spec.t === "choice" && (spec.opts?.length ?? 0) > 5) || (spec.t === "actions" && (spec.hint?.length ?? 0) > 46)
    clickable: spec.t === "toggle"
    divider: index < count - 1
    onTapped: Config.setNestedValue(spec.path, !value)
    readonly property real inner: width - 32
    picked: view?.focusId === rowId
    changed: !!spec.path && spec.def !== undefined && !["list", "looktiles"].includes(spec.t) && JSON.stringify(value) !== JSON.stringify(spec.def)
    onUndo: Config.setNestedValue(spec.path, spec.def)
    // the keyboard: left and right change it, Enter flips or presses it
    function act(dx: int): void {
        const vals = (spec.opts ?? []).map(o => typeof o === "object" ? o.v : o), set = v => Config.setNestedValue(spec.path, v)
        if (spec.t === "toggle") set(dx === 0 ? !value : dx > 0)
        else if (spec.t === "choice" || spec.t === "looktiles" || spec.t === "readertiles") { const at = vals.indexOf(value); set(vals[dx === 0 ? (at + 1) % vals.length : Math.max(0, Math.min(vals.length - 1, at + dx))]) }
        else if (spec.t === "step") set(Math.max(spec.min, Math.min(spec.max, Number(value) + dx * spec.by)))
        else if (spec.t === "slider") set(Math.max(0, Math.min(1, Math.round((Number(value) + dx * 0.05) * 100) / 100)))
        else if (spec.t === "themes") { const ids = ["wallpaper"].concat(Themes.list.map(t => t.id)); Themes.pick(ids[Math.max(0, Math.min(ids.length - 1, ids.indexOf(Themes.current) + dx))]) }
        else if (dx === 0 && spec.acts) Quickshell.execDetached(spec.acts[0].cmd)
    }

    Loader {
        sourceComponent: ({ looktiles: looksC, locktiles: lockC, readertiles: lockC, changed: changedC, themes: themesC, flags: flagsC, lookpreview: lookC, reset: resetC, text: textC, toggle: toggleC, slider: sliderC, choice: row.spec.art ? artC : (row.stacked ? wrapC : chipsC), step: (row.spec.max - row.spec.min) / row.spec.by > 8 ? rangeC : stepC, actions: actionsC, info: infoC,
            preview: previewC, user: userC, profiles: profilesC, binds: bindsC, cards: cardsC, swatches: swatchC, list: listC,
            overview: overviewC, wallpaper: wallpaperC, fingerprint: fingerC })[row.spec.t]
    }

    // ---- controls
    Component { id: themesC; Column { width: row.inner; spacing: 10
        ThemeTiles { width: parent.width }
        BarButton {
            id: folderBtn
            readonly property var t: Themes.list.find(t => t.id === Themes.current) ?? null
            visible: t !== null; tone: "tonal"; height: 32; width: folderText.implicitWidth + 28; radius: 16
            onTapped: Quickshell.execDetached(["qs", "ipc", "--pid", String(Quickshell.processId), "call", "wallpaper", "folder", folderBtn.t.folder])
            BarText { id: folderText; anchors.centerIn: parent; text: "Show " + (folderBtn.t?.name ?? "") + " wallpapers"; color: folderBtn.ink }
        } } }
    Component { id: lockC; LockTiles { width: row.inner; readers: row.spec.t === "readertiles"; opts: row.spec.opts; value: row.value; onPicked: v => Config.setNestedValue(row.spec.path, v) } }
    Component { id: looksC; LookTiles { width: row.inner } }
    // every row that is not as it came; a click goes there
    Component { id: changedC; Column {
        id: ch
        width: row.inner
        readonly property var items: {
            const out = []
            app.pages.forEach((p, pi) => { if (pi > 0) p.groups.forEach((g, gi) => g.rows.forEach((r, ri) => {
                if (r.path && r.def !== undefined && !["list", "reset"].includes(r.t) && JSON.stringify(Config.getNestedValue(r.path, r.def)) !== JSON.stringify(r.def)) out.push({ page: pi, id: "p" + pi + "g" + gi + "r" + ri, label: r.label, where: p.name, spec: r })
            })) })
            return out
        }
        BarText { visible: ch.items.length === 0; height: 32; text: "Nothing yet. Everything is as it came."; color: BarStyle.subtext }
        Repeater {
            model: ch.items.slice(0, 6)
            delegate: Item {
                id: one
                required property var modelData
                width: ch.width; height: 36
                Rectangle { anchors { fill: parent; leftMargin: -8; rightMargin: -8 } radius: BarStyle.radiusSmall; color: oneHov.hovered ? BarStyle.hoverFill : "transparent" }
                HoverHandler { id: oneHov; cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: row.view.jump(one.modelData) }
                BarText { anchors.verticalCenter: parent.verticalCenter; text: one.modelData.label }
                BarText { anchors { right: back.left; rightMargin: 10; verticalCenter: parent.verticalCenter } text: one.modelData.where; color: BarStyle.subtext; font.pixelSize: BarStyle.px(12) }
                PanelButton { id: back; anchors { right: parent.right; verticalCenter: parent.verticalCenter } tone: "plain"; size: 28; iconSize: 16; icon: "undo"; tip: "Put it back"; onTapped: Config.setNestedValue(one.modelData.spec.path, one.modelData.spec.def) }
            }
        }
        BarText { visible: ch.items.length > 6; height: 28; text: "and " + (ch.items.length - 6) + " more"; color: BarStyle.subtext }
    } }
    Component { id: lookC; LookPreview { width: row.inner } }
    Component { id: rangeC; RangeSlider { value: Number(row.value); min: row.spec.min; max: row.spec.max; by: row.spec.by; unit: row.spec.unit ?? ""; onMoved: v => Config.setNestedValue(row.spec.path, v) } }
    Component { id: resetC; BarButton {
        id: rb
        readonly property bool moved: Object.keys(row.spec.paths).some(k => JSON.stringify([...Config.getNestedValue(k, row.spec.paths[k])]) !== JSON.stringify(row.spec.paths[k]))
        enabled: moved; opacity: moved ? 1 : 0.45; tone: "tonal"; width: rbText.implicitWidth + 28; height: 32; radius: 16
        onTapped: { for (const k in row.spec.paths) Config.setNestedValue(k, row.spec.paths[k]) }
        BarText { id: rbText; anchors.centerIn: parent; text: rb.moved ? row.spec.text : "As it came"; color: rb.ink } } }
    // each one on or off; the ones that are off are the list that is saved
    Component { id: flagsC; Flow { width: row.inner; spacing: 6; Repeater { model: row.spec.opts; delegate: BarButton {
        id: fl
        required property var modelData
        readonly property var off: [...(row.value ?? [])]
        toggled: !off.includes(modelData.v); tone: "tonal"; width: flText.implicitWidth + 26; height: 32; radius: 16
        onTapped: { const next = off.includes(modelData.v) ? off.filter(v => v !== modelData.v) : off.concat([modelData.v]); if (next.length < row.spec.opts.length) Config.setNestedValue(row.spec.path, next) }
        BarText { id: flText; anchors.centerIn: parent; text: fl.modelData.l; color: fl.ink } } } } }
    Component { id: sliderC; BarSlider { width: 240; icon: "volume_up"; value: Number(row.value); onMoved: v => Config.setNestedValue(row.spec.path, Math.round(v * 100) / 100) } }
    Component { id: fingerC; FingerprintPage { width: row.inner } }
    Component { id: toggleC; BarSwitch { checked: !!row.value; onToggled: Config.setNestedValue(row.spec.path, !row.value) } }
    Component {
        id: chipC
        BarButton {
            id: chip
            required property var modelData
            readonly property var v: typeof modelData === "object" ? modelData.v : modelData
            readonly property bool on: row.value === v
            tone: row.stacked ? "outlined" : "plain"
            toggled: on
            width: chipText.implicitWidth + 24; height: 30; radius: 15
            onTapped: Config.setNestedValue(row.spec.path, chip.v)
            BarText { id: chipText; anchors.centerIn: parent; text: typeof chip.modelData === "object" ? chip.modelData.l : String(chip.modelData); color: chip.ink; font.weight: chip.on ? Font.DemiBold : Font.Medium }
        }
    }
    Component {
        id: chipsC
        Item {
            width: chipRow.width + 8; height: 38
            Rectangle { anchors.fill: parent; radius: 19; color: BarStyle.card }
            Row { id: chipRow; x: 4; anchors.verticalCenter: parent.verticalCenter; spacing: 2
                Repeater { model: row.spec.opts ?? []; delegate: chipC } }
        }
    }
    Component { id: wrapC; Flow { width: row.inner; spacing: 6; Repeater { model: row.spec.opts ?? []; delegate: chipC } } }
    Component {
        id: artC
        Row {
            spacing: 10
            Repeater {
                model: row.spec.opts ?? []
                delegate: ArtTile {
                    required property var modelData
                    art: row.spec.art; val: String(modelData)
                    label: row.spec.names?.[modelData] ?? String(modelData).charAt(0).toUpperCase() + String(modelData).slice(1)
                    selected: row.value === modelData
                    onTapped: Config.setNestedValue(row.spec.path, modelData)
                }
            }
        }
    }
    Component {
        id: stepC
        Row {
            spacing: 6
            BarButton {
                tone: "tonal"; width: 32; height: 32; radius: 16
                onTapped: Config.setNestedValue(row.spec.path, Math.max(row.spec.min, Number(row.value) - row.spec.by))
                BarIcon { anchors.centerIn: parent; name: "remove"; size: 18; color: BarStyle.text }
            }
            BarText { width: 52; horizontalAlignment: Text.AlignHCenter; anchors.verticalCenter: parent.verticalCenter; text: String(row.value); font.weight: Font.DemiBold }
            BarButton {
                tone: "tonal"; width: 32; height: 32; radius: 16
                onTapped: Config.setNestedValue(row.spec.path, Math.min(row.spec.max, Number(row.value) + row.spec.by))
                BarIcon { anchors.centerIn: parent; name: "add"; size: 18; color: BarStyle.text }
            }
        }
    }
    Component {
        id: actionsC
        Row {
            spacing: 6
            Repeater {
                model: row.spec.acts ?? []
                delegate: BarButton {
                    id: ab
                    required property var modelData
                    tone: "filled"
                    width: abText.implicitWidth + 30; height: 34; radius: BarStyle.radiusSmall
                    onTapped: Quickshell.execDetached(ab.modelData.cmd)
                    BarText { id: abText; anchors.centerIn: parent; text: ab.modelData.text; font.pixelSize: BarStyle.px(12); font.weight: Font.Medium; color: ab.ink }
                }
            }
        }
    }
    Component { id: infoC; BarText { text: app[row.spec.key ?? ""] ?? ""; color: BarStyle.accent; font.weight: Font.Medium } }
    Component {
        id: previewC
        Column {
            spacing: 2
            BarText { anchors.right: parent.right; text: DateTime.time; font.pixelSize: BarStyle.px(28); font.weight: Font.DemiBold }
            BarText { anchors.right: parent.right; text: DateTime.date + "   ·   " + DateTime.shortDate; color: BarStyle.subtext }
        }
    }

    // ---- the wallpaper in use, with its buttons
    Component {
        id: wallpaperC
        Row {
            spacing: 16
            ClippingRectangle {
                width: 176; height: 99; radius: BarStyle.radiusSmall; color: BarStyle.surface
                Image { anchors.fill: parent; source: WallpaperState.thumbUrl(WallpaperState.current) || "file://" + WallpaperState.current; fillMode: Image.PreserveAspectCrop; asynchronous: true; sourceSize.width: 352 }
            }
            Row {
                anchors.verticalCenter: parent.verticalCenter; spacing: 6
                Repeater {
                    model: row.spec.acts
                    delegate: BarButton {
                        id: wb
                        required property var modelData
                        tone: "filled"
                        width: wbText.implicitWidth + 30; height: 34; radius: BarStyle.radiusSmall
                        onTapped: Quickshell.execDetached(wb.modelData.cmd)
                        BarText { id: wbText; anchors.centerIn: parent; text: wb.modelData.text; font.pixelSize: BarStyle.px(12); font.weight: Font.Medium; color: wb.ink }
                    }
                }
            }
        }
    }

    // ---- the person: picture, name, and buttons to change them
    Component {
        id: userC
        Item {
            width: row.inner; height: 96
            LockAvatar { x: 0; anchors.verticalCenter: parent.verticalCenter; size: 78 }
            Rectangle {
                x: 100; y: 10; width: 280; height: 36; radius: BarStyle.radiusSmall
                color: BarStyle.card; border.width: 1; border.color: nameIn.activeFocus ? BarStyle.accent : BarStyle.edge
                TextInput {
                    id: nameIn
                    x: 16; width: parent.width - 32; anchors.verticalCenter: parent.verticalCenter
                    color: BarStyle.text; font.pixelSize: BarStyle.px(16); font.weight: Font.DemiBold; clip: true
                    font.family: Appearance.font.family.expressive
                    text: Config.options?.account?.name || SystemInfo.displayName
                    onEditingFinished: Config.setNestedValue("account.name", text.trim())
                }
            }
            Row {
                x: 100; y: 56; spacing: 8
                Repeater {
                    model: [{ text: "Change picture…", a: "pick" }, { text: "Remove picture", a: "clear" }]
                    delegate: BarButton {
                        id: ub
                        required property var modelData
                        tone: "outlined"
                        width: ubText.implicitWidth + 28; height: 30; radius: BarStyle.radiusSmall
                        onTapped: { if (ub.modelData.a === "pick") picker.running = true; else Config.setNestedValue("account.avatar", "") }
                        BarText { id: ubText; anchors.centerIn: parent; text: ub.modelData.text; font.pixelSize: BarStyle.px(12); color: ub.ink }
                    }
                }
            }
            Process {
                id: picker
                command: ["zenity", "--file-selection", "--title=Profile picture", "--file-filter=Images | *.png *.jpg *.jpeg *.webp", "--filename=" + Quickshell.env("HOME") + "/Pictures/"]
                stdout: StdioCollector { onStreamFinished: { const f = text.trim(); if (f.length > 0) Config.setNestedValue("account.avatar", f) } }
            }
        }
    }

    // ---- saved set-ups
    Component {
        id: profilesC
        Column {
            id: profCol
            width: row.inner; spacing: 6
            Repeater {
                model: Profiles.list
                delegate: Rectangle {
                    id: prof
                    required property var modelData
                    readonly property bool on: Profiles.active === modelData.name
                    width: profCol.width; height: 46; radius: BarStyle.radiusSmall
                    color: on ? BarStyle.accentContainer : "transparent"
                    border.width: 1; border.color: on ? BarStyle.accent : BarStyle.edge
                    Image {
                        x: 8; anchors.verticalCenter: parent.verticalCenter; width: 52; height: 32
                        source: WallpaperState.thumbUrl(prof.modelData.wallpaper)
                        fillMode: Image.PreserveAspectCrop; asynchronous: true; sourceSize.width: 120
                    }
                    BarText { x: 72; anchors.verticalCenter: parent.verticalCenter; text: prof.modelData.name; font.weight: Font.DemiBold }
                    Row {
                        anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                        spacing: 6
                        BarButton {
                            id: applyBtn
                            tone: "filled"; width: 64; height: 30; radius: BarStyle.radiusSmall
                            onTapped: Profiles.apply(prof.modelData.name)
                            BarText { anchors.centerIn: parent; text: prof.on ? "Active" : "Apply"; font.pixelSize: BarStyle.px(12); color: applyBtn.ink }
                        }
                        BarButton {
                            tone: "plain"; width: 30; height: 30; radius: BarStyle.radiusSmall
                            onTapped: Profiles.remove(prof.modelData.name)
                            BarIcon { anchors.centerIn: parent; name: "delete"; size: 17; color: BarStyle.subtext }
                        }
                    }
                }
            }
            Row {
                spacing: 8
                Rectangle {
                    width: 240; height: 34; radius: BarStyle.radiusSmall; color: BarStyle.card; border.width: 1; border.color: profIn.activeFocus ? BarStyle.accent : BarStyle.edge
                    TextInput {
                        id: profIn
                        x: 14; width: parent.width - 28; anchors.verticalCenter: parent.verticalCenter
                        color: BarStyle.text; font.pixelSize: BarStyle.fontSize; clip: true
                        font.family: Appearance.font.family.expressive
                        onAccepted: { Profiles.capture(text); text = "" }
                    }
                    BarText { x: 14; anchors.verticalCenter: parent.verticalCenter; visible: profIn.text.length === 0; text: "Name for the current set-up"; color: BarStyle.subtext; font.pixelSize: BarStyle.px(12) }
                }
                BarButton {
                    id: saveBtn
                    tone: "filled"; width: 70; height: 34; radius: BarStyle.radiusSmall
                    onTapped: { Profiles.capture(profIn.text); profIn.text = "" }
                    BarText { anchors.centerIn: parent; text: "Save"; font.pixelSize: BarStyle.px(12); font.weight: Font.DemiBold; color: saveBtn.ink }
                }
            }
        }
    }

    // ---- accent colours: the wallpaper's, then a few fixed ones
    Component {
        id: swatchC
        Column {
          spacing: 16
          Row {
            spacing: 10
            Repeater {
                model: [{ hex: "" }].concat(["#ef5350", "#ff7043", "#ffca28", "#66bb6a", "#26a69a", "#42a5f5", "#7e57c2", "#ec407a", "#bdbdbd"].map(h => ({ hex: h })))
                delegate: Rectangle {
                    id: sw
                    required property var modelData
                    readonly property bool on: (Config.options?.colours?.accent ?? "") === modelData.hex
                    width: 34; height: 34; radius: BarStyle.radiusSmall
                    color: modelData.hex === "" ? WallustTheme.wallAccent : modelData.hex
                    border.width: on ? 3 : 1; border.color: on ? BarStyle.text : BarStyle.edge
                    scale: swHov.hovered ? 1.1 : 1
                    Behavior on scale { NumberAnimation { duration: BarStyle.ms(90) } }
                    BarIcon { anchors.centerIn: parent; visible: sw.modelData.hex === ""; name: "wallpaper"; size: 16; color: "#000000"; opacity: 0.7 }
                    BarIcon { anchors.centerIn: parent; visible: sw.on && sw.modelData.hex !== ""; name: "check"; size: 18; color: "#000000"; opacity: 0.75 }
                    HoverHandler { id: swHov; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: Config.setNestedValue("colours.accent", sw.modelData.hex) }
                }
            }
          }
          // the accent as it will look: a filled button, a tonal chip, a bar, a switch
          Row {
            spacing: 16
            Rectangle { width: 92; height: 34; radius: BarStyle.radiusSmall; color: BarStyle.accent
                BarText { anchors.centerIn: parent; text: "Button"; font.pixelSize: BarStyle.px(12); font.weight: Font.DemiBold; color: BarStyle.onAccent } }
            Rectangle { width: 92; height: 34; radius: BarStyle.radiusSmall; color: BarStyle.accentContainer
                BarText { anchors.centerIn: parent; text: "Chip"; font.pixelSize: BarStyle.px(12); font.weight: Font.DemiBold; color: BarStyle.onAccentContainer } }
            Rectangle { anchors.verticalCenter: parent.verticalCenter; width: 120; height: 8; radius: 4; color: BarStyle.cardHigh
                Rectangle { width: 72; height: 8; radius: 4; color: BarStyle.accent } }
            BarSwitch { checked: true; enabled: false }
          }
        }
    }

    // ---- a list of words: each one with a remove button, and a field to add
    Component {
        id: listC
        Column {
            width: row.inner; spacing: 8
            Flow {
                width: parent.width; spacing: 6
                Repeater {
                    model: Config.getNestedValue(row.spec.path, [])
                    delegate: Rectangle {
                        id: tag
                        required property var modelData
                        height: 28; radius: BarStyle.radiusSmall; width: tagText.implicitWidth + 40
                        color: BarStyle.cardHigh
                        BarText { id: tagText; x: 12; anchors.verticalCenter: parent.verticalCenter; text: String(tag.modelData); font.pixelSize: BarStyle.px(12) }
                        BarIcon { anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter } name: "close"; size: 14; color: BarStyle.subtext }
                        HoverHandler { cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: Config.setNestedValue(row.spec.path, Config.getNestedValue(row.spec.path, []).filter(w => w !== tag.modelData)) }
                    }
                }
            }
            Rectangle {
                width: 240; height: 32; radius: BarStyle.radiusSmall; color: BarStyle.card; border.width: 1; border.color: addIn.activeFocus ? BarStyle.accent : BarStyle.edge
                TextInput {
                    id: addIn
                    x: 14; width: parent.width - 28; anchors.verticalCenter: parent.verticalCenter
                    color: BarStyle.text; font.pixelSize: BarStyle.fontSize; clip: true
                    font.family: Appearance.font.family.expressive
                    onAccepted: { const w = row.spec.keepCase ? text.trim() : text.trim().toLowerCase(); if (w.length > 0) Config.setNestedValue(row.spec.path, Config.getNestedValue(row.spec.path, []).concat([w])); text = "" }
                }
                BarText { x: 14; anchors.verticalCenter: parent.verticalCenter; visible: addIn.text.length === 0; text: row.spec.ghost ?? "Add a name, then Enter"; color: BarStyle.subtext; font.pixelSize: BarStyle.px(12) }
            }
        }
    }

    Component {
        id: textC
        Row {
            spacing: 8
            Rectangle {
                width: 220; height: 32; radius: BarStyle.radiusSmall; color: BarStyle.card; border.width: 1; border.color: cityIn.activeFocus ? BarStyle.accent : BarStyle.edge
                TextInput {
                    id: cityIn
                    x: 14; width: parent.width - 28; anchors.verticalCenter: parent.verticalCenter
                    color: BarStyle.text; font.pixelSize: BarStyle.fontSize; clip: true
                    font.family: Appearance.font.family.expressive
                    text: String(row.value ?? "")
                    onAccepted: { Config.setNestedValue(row.spec.path, text.trim()); focus = false }
                }
                BarText { x: 14; anchors.verticalCenter: parent.verticalCenter; visible: cityIn.text.length === 0 && !cityIn.activeFocus; text: row.spec.ghost ?? "Network address"; color: BarStyle.subtext; font.pixelSize: BarStyle.px(12) }
            }
        }
    }

    // ---- desktop widgets: a tile for each
    Component {
        id: cardsC
        Flow {
            width: row.inner; spacing: 8
            Repeater {
                model: WidgetRegistry.cards
                delegate: BarButton {
                    id: tile
                    required property var modelData
                    readonly property bool on: Config.getNestedValue("desktopWidgets." + modelData.name + ".enable", false)
                    tone: "outlined"; toggled: on
                    width: tileRow.implicitWidth + 26; height: 38; radius: BarStyle.radiusSmall
                    onTapped: Config.setNestedValue("desktopWidgets." + tile.modelData.name + ".enable", !tile.on)
                    Row {
                        id: tileRow
                        anchors.centerIn: parent; spacing: 7
                        BarIcon { anchors.verticalCenter: parent.verticalCenter; name: tile.on ? "check" : tile.modelData.icon; size: 17; color: tile.inkSoft }
                        BarText { anchors.verticalCenter: parent.verticalCenter; text: tile.modelData.title; font.pixelSize: BarStyle.px(12); font.weight: Font.Medium; color: tile.ink }
                    }
                }
            }
        }
    }

    // ---- every keyboard shortcut, with a button to change each
    Component {
        id: bindsC
        Column {
            id: bindsCol
            width: row.inner; spacing: 2
            BarText { visible: NiriBinds.message.length > 0; text: NiriBinds.message; color: NiriBinds.message === "Changed" ? BarStyle.accent : BarStyle.danger; font.pixelSize: BarStyle.px(12) }
            Repeater {
                model: NiriBinds.list
                delegate: Item {
                    id: bind
                    required property var modelData
                    readonly property bool editing: app.rebinding === modelData.key
                    readonly property string rowId: "bind:" + modelData.key
                    width: bindsCol.width; height: 44
                    Component.onCompleted: view.rows[rowId] = bind
                    Component.onDestruction: if (view.rows[rowId] === bind) delete view.rows[rowId]
                    BarHoverFill { anchors.fill: parent; hovered: bindHov.hovered || bind.editing }
                    Rectangle {
                        id: bflash
                        anchors.fill: parent; radius: BarStyle.radiusSmall; color: BarStyle.accent; opacity: 0
                        SequentialAnimation { id: bAnim
                            NumberAnimation { target: bflash; property: "opacity"; to: 0.28; duration: BarStyle.ms(280) }
                            PauseAnimation { duration: 1100 }
                            NumberAnimation { target: bflash; property: "opacity"; to: 0; duration: 700 } }
                    }
                    Connections { target: view; function onHighlightIdChanged() { if (view.highlightId === bind.rowId) bAnim.restart() } }
                    HoverHandler { id: bindHov }
                    BarText { x: 12; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 320; elide: Text.ElideRight; text: NiriBinds.nameOf(bind.modelData) }
                    Row {
                        visible: !bind.editing
                        anchors { right: changeBtn.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
                        spacing: 4
                        Repeater {
                            model: bind.modelData.key.split("+")
                            delegate: Rectangle {
                                id: cap
                                required property var modelData
                                height: 26; width: Math.max(26, capText.implicitWidth + 16); radius: 8
                                color: BarStyle.card; border.width: 1; border.color: BarStyle.edge
                                BarText { id: capText; anchors.centerIn: parent; text: cap.modelData === "Mod" ? "Super" : cap.modelData; font.pixelSize: BarStyle.px(11); font.weight: Font.Medium }
                            }
                        }
                    }
                    Rectangle {
                        id: capture
                        visible: bind.editing
                        anchors { right: changeBtn.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
                        width: 230; height: 30; radius: BarStyle.radiusSmall; color: BarStyle.surface; border.width: 2; border.color: BarStyle.accent
                        property string combo: ""
                        onVisibleChanged: if (visible) { combo = ""; grab.forceActiveFocus() }
                        BarText { anchors.centerIn: parent; text: capture.combo.length > 0 ? capture.combo.replace("Mod", "Super") : "Press the new keys…"; font.pixelSize: BarStyle.px(12); color: capture.combo.length > 0 ? BarStyle.text : BarStyle.subtext }
                        Item {
                            id: grab
                            focus: bind.editing
                            Keys.onPressed: event => {
                                event.accepted = true
                                if (event.key === Qt.Key_Escape) { app.rebinding = ""; return }
                                const c = app.comboOf(event)
                                if (c !== "") capture.combo = c
                            }
                        }
                    }
                    BarButton {
                        id: changeBtn
                        anchors { right: parent.right; rightMargin: 4; verticalCenter: parent.verticalCenter }
                        tone: bind.editing && capture.combo.length > 0 ? "filled" : "outlined"
                        width: 76; height: 30; radius: BarStyle.radiusSmall
                        onTapped: {
                            if (!bind.editing) { NiriBinds.message = ""; app.rebinding = bind.modelData.key }
                            else if (capture.combo.length > 0) { NiriBinds.rebind(bind.modelData.key, capture.combo); app.rebinding = "" }
                            else app.rebinding = ""
                        }
                        BarText { anchors.centerIn: parent; font.pixelSize: BarStyle.px(12); text: bind.editing ? (capture.combo.length > 0 ? "Save" : "Cancel") : "Change"; color: changeBtn.ink }
                    }
                }
            }
        }
    }

    // ---- the landing page: you, the wallpaper, quick switches, and a door to every page
    Component {
        id: overviewC
        Column {
            id: overviewCol
            width: row.inner; spacing: 16
            topPadding: 8; bottomPadding: 8
            Rectangle {
                width: parent.width; height: 128; radius: BarStyle.radiusMedium
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0; color: Qt.rgba(BarStyle.accent.r, BarStyle.accent.g, BarStyle.accent.b, 0.28) }
                    GradientStop { position: 1; color: Qt.rgba(BarStyle.accent.r, BarStyle.accent.g, BarStyle.accent.b, 0.04) }
                }
                border.width: 1; border.color: BarStyle.edge
                LockAvatar { x: 22; anchors.verticalCenter: parent.verticalCenter; size: 84 }
                Column {
                    x: 126; anchors.verticalCenter: parent.verticalCenter; spacing: 4
                    width: parent.width - 126 - 132 - 18 - 16
                    BarText { width: parent.width; elide: Text.ElideRight; text: "Hello, " + (Config.options?.account?.name || SystemInfo.displayName); font.pixelSize: BarStyle.px(24); font.weight: Font.DemiBold }
                    BarText { width: parent.width; elide: Text.ElideRight; text: DateTime.date; color: BarStyle.subtext }
                    BarText { width: parent.width; wrapMode: Text.WordWrap; maximumLineCount: 2; elide: Text.ElideRight; text: "Up " + DateTime.uptime; color: BarStyle.subtext }
                    BarText { visible: Profiles.active !== ""; width: parent.width; elide: Text.ElideRight; text: "Profile: " + Profiles.active; color: BarStyle.accent; font.pixelSize: BarStyle.px(12) }
                }
                ClippingRectangle {
                    anchors { right: parent.right; rightMargin: 18; verticalCenter: parent.verticalCenter }
                    width: 132; height: 82; radius: BarStyle.radiusSmall; color: BarStyle.surface
                    Image { anchors.fill: parent; source: WallpaperState.thumbUrl(WallpaperState.current) || "file://" + WallpaperState.current; fillMode: Image.PreserveAspectCrop; asynchronous: true; sourceSize.width: 264 }
                    TapHandler { onTapped: Quickshell.execDetached(["qs", "ipc", "--pid", String(Quickshell.processId), "call", "wallpaper", "open"]) }
                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                    Rectangle { anchors { left: parent.left; right: parent.right; bottom: parent.bottom } height: 26; color: Qt.rgba(0, 0, 0, 0.6)
                        BarText { anchors.centerIn: parent; text: "Change wallpaper"; font.pixelSize: BarStyle.px(11); color: "white" } }
                }
            }
            Flow {
                width: parent.width; spacing: 12
                Repeater {
                    model: [
                        { icon: "music_note", text: "Orbit", on: false, tap: () => Quickshell.execDetached(["qs", "ipc", "--pid", String(Quickshell.processId), "call", "music", "open"]) },
                        { icon: "self_improvement", text: "Focus mode", on: BarTools.focusMode, tap: () => BarTools.toggleFocusMode() },
                        { icon: "notifications_off", text: "Do not disturb", on: Notifications.silent, tap: () => Notifications.toggleSilent() },
                        { icon: "bedtime", text: "Night light", on: BarTools.nightLight, tap: () => BarTools.toggleNightLight() },
                        { icon: "coffee", text: "Caffeine", on: BarTools.caffeine, tap: () => BarTools.toggleCaffeine() },
                        { icon: "wifi", text: "Wi-Fi", on: NetLink.iwd ? NetLink.wifiEnabled : Network.wifiEnabled, tap: () => NetLink.iwd ? NetLink.setPowered(!NetLink.wifiEnabled) : Network.toggleWifi() },
                        { icon: "bluetooth", text: "Bluetooth", on: BluetoothStatus.enabled, tap: () => { const a = Bluetooth.defaultAdapter; if (a) a.enabled = !a.enabled } }
                    ]
                    delegate: BarButton {
                        id: sq
                        required property var modelData
                        tone: "tonal"; toggled: modelData.on
                        width: sqRow.implicitWidth + 28; height: 40; radius: BarStyle.radiusSmall
                        onTapped: sq.modelData.tap()
                        Row {
                            id: sqRow
                            anchors.centerIn: parent; spacing: 8
                            BarIcon { anchors.verticalCenter: parent.verticalCenter; name: sq.modelData.icon; size: 18; color: sq.inkSoft }
                            BarText { anchors.verticalCenter: parent.verticalCenter; text: sq.modelData.text; font.weight: Font.Medium; color: sq.ink }
                        }
                    }
                }
            }
        }
    }
}
