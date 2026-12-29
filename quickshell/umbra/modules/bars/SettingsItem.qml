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
    readonly property bool block: ["list", "profiles", "binds", "cards", "swatches", "overview", "user", "wallpaper", "fingerprint", "themes", "flags", "lookpreview", "looktiles", "locktiles", "readertiles", "changed", "browser", "dayslots", "phone", "boot", "screentime"].includes(spec.t)
    rowId: "p" + pageIndex + "g" + groupIndex + "r" + index
    registry: view.rows
    carded: !["overview", "changed"].includes(spec.t)
    highlightId: view.highlightId
    title: ["overview", "user", "fingerprint", "lookpreview", "changed", "browser", "screentime"].includes(spec.t) ? "" : spec.t === "wallpaper" ? pictureName(WallpaperState.current) : spec.label
    function pictureName(path: string): string { const n = path.replace(/.*\//, "").replace(/\.[^.]+$/, "").replace(/[-_]+/g, " "); return n.charAt(0).toUpperCase() + n.slice(1) }
    icon: spec.t === "overview" || spec.t === "user" ? "" : (spec.icon ?? "")
    hint: spec.t === "overview" ? "" : (spec.hint ?? "")
    stacked: block || !!spec.art || !!spec.wrap || (spec.t === "choice" && (spec.opts?.length ?? 0) > 5) || (spec.t === "actions" && (spec.hint?.length ?? 0) > 46)
    clickable: spec.t === "toggle"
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
        sourceComponent: ({ browser: browserC, looktiles: looksC, locktiles: lockC, readertiles: lockC, changed: changedC, themes: themesC, flags: flagsC, reset: resetC, text: textC, toggle: toggleC, slider: sliderC, choice: row.spec.art ? artC : (row.stacked ? wrapC : chipsC), step: (row.spec.max - row.spec.min) / row.spec.by > 8 ? rangeC : stepC, actions: actionsC, info: infoC,
            preview: previewC, user: userC, profiles: profilesC, binds: bindsC, cards: cardsC, swatches: swatchC, list: listC,
            overview: overviewC, wallpaper: wallpaperC, fingerprint: fingerC, dayslots: dayC, phone: phoneC, boot: bootC, screentime: timeC, forget: forgetC })[row.spec.t]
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
    Component { id: browserC; BrowserTiles { width: row.inner } }
    Component { id: bootC; BootRow { width: row.inner } }
    Component { id: dayC; DaySlots { width: row.inner } }
    Component { id: timeC; ScreenTimePage { width: row.inner } }
    // pressed twice, because it cannot be undone
    Component { id: forgetC; BarButton { id: fb; property bool sure: false; tone: sure ? "filled" : "tonal"; accentColor: BarStyle.danger; inkOnAccentColor: BarStyle.surface; width: fbText.width + 32; height: 36; radius: 18
        onTapped: { if (!sure) { sure = true; calm.restart() } else { sure = false; ScreenTime.forget() } }
        Timer { id: calm; interval: 4000; onTriggered: fb.sure = false }
        BarText { id: fbText; anchors.centerIn: parent; text: fb.sure ? "Press again to delete" : "Delete all"; color: fb.ink; font.weight: Font.DemiBold } } }
    Component { id: phoneC; PhoneSection { width: row.inner; watching: true } }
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
                BarText { anchors { right: back.left; rightMargin: 10; verticalCenter: parent.verticalCenter } text: one.modelData.where; color: BarStyle.subtext; font.pixelSize: BarStyle.px(14) }
                PanelButton { id: back; anchors { right: parent.right; verticalCenter: parent.verticalCenter } tone: "plain"; size: 28; iconSize: 16; icon: "undo"; tip: "Put it back"; onTapped: Config.setNestedValue(one.modelData.spec.path, one.modelData.spec.def) }
            }
        }
        BarText { visible: ch.items.length > 6; height: 28; text: "and " + (ch.items.length - 6) + " more"; color: BarStyle.subtext }
    } }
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
    Component { id: sliderC; BarSlider { width: 240; icon: row.spec.icon ?? ""; value: Number(row.value); onMoved: v => Config.setNestedValue(row.spec.path, Math.round(v * 100) / 100) } }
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
                    BarText { id: abText; anchors.centerIn: parent; text: ab.modelData.text; font.pixelSize: BarStyle.px(14); font.weight: Font.Medium; color: ab.ink }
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
        Column {
            spacing: 14
            ClippingRectangle {
                width: row.inner; height: Math.round(width * 0.44); radius: BarStyle.radiusMedium; color: BarStyle.surface
                Image { anchors.fill: parent; source: WallpaperState.thumbUrl(WallpaperState.current) || "file://" + WallpaperState.current; fillMode: Image.PreserveAspectCrop; asynchronous: true; sourceSize.width: 1000 }
            }
            Row {
                spacing: 8
                Repeater {
                    model: row.spec.acts
                    delegate: BarButton {
                        id: wb
                        required property var modelData
                        tone: "filled"
                        width: wbText.implicitWidth + 36; height: 38; radius: BarStyle.radiusMedium
                        onTapped: Quickshell.execDetached(wb.modelData.cmd)
                        BarText { id: wbText; anchors.centerIn: parent; text: wb.modelData.text; font.pixelSize: BarStyle.px(14); font.weight: Font.Medium; color: wb.ink }
                    }
                }
            }
            // the ones before it, one press away
            BarText { visible: earlier.list.length > 0; text: "Used before"; color: BarStyle.subtext; font.pixelSize: BarStyle.px(14) }
            Row {
                id: earlier
                readonly property var list: WallpaperState.history.filter(p => p !== WallpaperState.current).slice(0, 5)
                spacing: 10
                Repeater {
                    model: earlier.list
                    delegate: ClippingRectangle {
                        id: old
                        required property string modelData
                        width: Math.floor((row.inner - 40) / 5); height: Math.round(width * 0.6); radius: BarStyle.radiusSmall; color: BarStyle.cardHigh
                        Image { anchors.fill: parent; source: WallpaperState.thumbUrl(old.modelData) || "file://" + old.modelData; fillMode: Image.PreserveAspectCrop; asynchronous: true; sourceSize.width: 320; scale: oldHov.hovered ? 1.05 : 1; Behavior on scale { NumberAnimation { duration: BarStyle.motionFast } } }
                        HoverHandler { id: oldHov; cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: WallpaperState.apply(old.modelData, "", 0.5, 0.5) }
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
                color: nameIn.activeFocus ? BarStyle.cardHigh : BarStyle.card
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
                        onTapped: { if (ub.modelData.a === "pick") row.view.picking = true; else Config.setNestedValue("account.avatar", "") }
                        BarText { id: ubText; anchors.centerIn: parent; text: ub.modelData.text; font.pixelSize: BarStyle.px(14); color: ub.ink }
                    }
                }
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
                    color: on ? BarStyle.accentContainer : BarStyle.card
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
                            BarText { anchors.centerIn: parent; text: prof.on ? "Active" : "Apply"; font.pixelSize: BarStyle.px(14); color: applyBtn.ink }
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
                    width: 240; height: 34; radius: BarStyle.radiusSmall; color: profIn.activeFocus ? BarStyle.cardHigh : BarStyle.card
                    TextInput {
                        id: profIn
                        x: 14; width: parent.width - 28; anchors.verticalCenter: parent.verticalCenter
                        color: BarStyle.text; font.pixelSize: BarStyle.fontSize; clip: true
                        font.family: Appearance.font.family.expressive
                        onAccepted: { Profiles.capture(text); text = "" }
                    }
                    BarText { x: 14; anchors.verticalCenter: parent.verticalCenter; visible: profIn.text.length === 0; text: "Name for the current set-up"; color: BarStyle.subtext; font.pixelSize: BarStyle.px(14) }
                }
                BarButton {
                    id: saveBtn
                    tone: "filled"; width: 70; height: 34; radius: BarStyle.radiusSmall
                    onTapped: { Profiles.capture(profIn.text); profIn.text = "" }
                    BarText { anchors.centerIn: parent; text: "Save"; font.pixelSize: BarStyle.px(14); font.weight: Font.DemiBold; color: saveBtn.ink }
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
                    border.width: on ? 3 : 0; border.color: BarStyle.text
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
                BarText { anchors.centerIn: parent; text: "Button"; font.pixelSize: BarStyle.px(14); font.weight: Font.DemiBold; color: BarStyle.inkOnAccent } }
            Rectangle { width: 92; height: 34; radius: BarStyle.radiusSmall; color: BarStyle.accentContainer
                BarText { anchors.centerIn: parent; text: "Chip"; font.pixelSize: BarStyle.px(14); font.weight: Font.DemiBold; color: BarStyle.inkOnAccentContainer } }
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
                        BarText { id: tagText; x: 12; anchors.verticalCenter: parent.verticalCenter; text: String(tag.modelData); font.pixelSize: BarStyle.px(14) }
                        BarIcon { anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter } name: "close"; size: 14; color: BarStyle.subtext }
                        HoverHandler { cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: Config.setNestedValue(row.spec.path, Config.getNestedValue(row.spec.path, []).filter(w => w !== tag.modelData)) }
                    }
                }
            }
            Rectangle {
                width: 240; height: 32; radius: BarStyle.radiusSmall; color: addIn.activeFocus ? BarStyle.cardHigh : BarStyle.card
                TextInput {
                    id: addIn
                    x: 14; width: parent.width - 28; anchors.verticalCenter: parent.verticalCenter
                    color: BarStyle.text; font.pixelSize: BarStyle.fontSize; clip: true
                    font.family: Appearance.font.family.expressive
                    onAccepted: { const w = row.spec.keepCase ? text.trim() : text.trim().toLowerCase(); if (w.length > 0) Config.setNestedValue(row.spec.path, Config.getNestedValue(row.spec.path, []).concat([w])); text = "" }
                }
                BarText { x: 14; anchors.verticalCenter: parent.verticalCenter; visible: addIn.text.length === 0; text: row.spec.ghost ?? "Add a name, then Enter"; color: BarStyle.subtext; font.pixelSize: BarStyle.px(14) }
            }
        }
    }

    Component {
        id: textC
        Row {
            spacing: 8
            Rectangle {
                width: 220; height: 32; radius: BarStyle.radiusSmall; color: cityIn.activeFocus ? BarStyle.cardHigh : BarStyle.card
                TextInput {
                    id: cityIn
                    x: 14; width: parent.width - 28; anchors.verticalCenter: parent.verticalCenter
                    color: BarStyle.text; font.pixelSize: BarStyle.fontSize; clip: true
                    font.family: Appearance.font.family.expressive
                    text: String(row.value ?? "")
                    onAccepted: { Config.setNestedValue(row.spec.path, text.trim()); focus = false }
                }
                BarText { x: 14; anchors.verticalCenter: parent.verticalCenter; visible: cityIn.text.length === 0 && !cityIn.activeFocus; text: row.spec.ghost ?? "Network address"; color: BarStyle.subtext; font.pixelSize: BarStyle.px(14) }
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
                        BarText { anchors.verticalCenter: parent.verticalCenter; text: tile.modelData.title; font.pixelSize: BarStyle.px(14); font.weight: Font.Medium; color: tile.ink }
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
            BarText { visible: NiriBinds.message.length > 0; text: NiriBinds.message; color: NiriBinds.message === "Changed" ? BarStyle.accent : BarStyle.danger; font.pixelSize: BarStyle.px(14) }
            Repeater {
                model: NiriBinds.list
                delegate: Item {
                    id: bind
                    required property var modelData
                    readonly property bool editing: app.rebinding === modelData.key
                    readonly property string rowId: "bind:" + modelData.key
                    width: bindsCol.width; height: 48
                    Component.onCompleted: view.rows[rowId] = bind
                    Component.onDestruction: if (view.rows[rowId] === bind) delete view.rows[rowId]
                    BarHoverFill { anchors.fill: parent; hovered: bindHov.hovered || bind.editing }
                    TapHandler { enabled: !bind.editing; onTapped: { NiriBinds.message = ""; app.rebinding = bind.modelData.key } }
                    Rectangle {
                        id: bflash
                        anchors.fill: parent; radius: BarStyle.radiusSmall; color: BarStyle.accent; opacity: 0
                        SequentialAnimation { id: bAnim
                            NumberAnimation { target: bflash; property: "opacity"; to: 0.28; duration: BarStyle.ms(280) }
                            PauseAnimation { duration: 1100 }
                            NumberAnimation { target: bflash; property: "opacity"; to: 0; duration: 700 } }
                    }
                    Connections { target: view; function onHighlightIdChanged() { if (view.highlightId === bind.rowId) bAnim.restart() } }
                    HoverHandler { id: bindHov; cursorShape: Qt.PointingHandCursor }
                    BarText { x: 12; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 320; elide: Text.ElideRight; text: NiriBinds.nameOf(bind.modelData); font.pixelSize: BarStyle.px(15) }
                    Row {
                        visible: !bind.editing
                        anchors { right: changeBtn.visible ? changeBtn.left : parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                        spacing: 4
                        Repeater {
                            model: NiriBinds.keysOf(bind.modelData.key)
                            delegate: Rectangle {
                                id: cap
                                required property var modelData
                                height: 28; width: Math.max(28, capText.implicitWidth + 18); radius: 8
                                color: BarStyle.card
                                BarText { id: capText; anchors.centerIn: parent; text: cap.modelData; font.pixelSize: BarStyle.px(14); font.weight: Font.Medium }
                            }
                        }
                    }
                    Rectangle {
                        id: capture
                        visible: bind.editing
                        anchors { right: changeBtn.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
                        width: 230; height: 30; radius: BarStyle.radiusSmall; color: BarStyle.cardHigh
                        property string combo: ""
                        onVisibleChanged: if (visible) { combo = ""; grab.forceActiveFocus() }
                        BarText { anchors.centerIn: parent; text: capture.combo.length > 0 ? capture.combo.replace("Mod", "Super") : "Press the new keys…"; font.pixelSize: BarStyle.px(14); color: capture.combo.length > 0 ? BarStyle.text : BarStyle.subtext }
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
                        visible: bindHov.hovered || bind.editing
                        anchors { right: parent.right; rightMargin: 4; verticalCenter: parent.verticalCenter }
                        tone: bind.editing && capture.combo.length > 0 ? "filled" : "outlined"
                        width: 76; height: 30; radius: BarStyle.radiusSmall
                        onTapped: {
                            if (!bind.editing) { NiriBinds.message = ""; app.rebinding = bind.modelData.key }
                            else if (capture.combo.length > 0) { NiriBinds.rebind(bind.modelData.key, capture.combo); app.rebinding = "" }
                            else app.rebinding = ""
                        }
                        BarText { anchors.centerIn: parent; font.pixelSize: BarStyle.px(14); text: bind.editing ? (capture.combo.length > 0 ? "Save" : "Cancel") : "Change"; color: changeBtn.ink }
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
            Item {
                width: parent.width; height: 168
                ClippingRectangle {
                    anchors.fill: parent; radius: BarStyle.radiusLarge; color: BarStyle.surface
                    Image { anchors.fill: parent; source: WallpaperState.thumbUrl(WallpaperState.current) || "file://" + WallpaperState.current; fillMode: Image.PreserveAspectCrop; asynchronous: true; sourceSize.width: 1200 }
                    Rectangle { anchors.fill: parent; gradient: Gradient { orientation: Gradient.Horizontal; GradientStop { position: 0; color: Qt.rgba(0, 0, 0, 0.7) } GradientStop { position: 1; color: Qt.rgba(0, 0, 0, 0.1) } } }
                }
                LockAvatar { x: 26; anchors.verticalCenter: parent.verticalCenter; size: 92 }
                Column {
                    x: 138; width: parent.width - x - 20; anchors.verticalCenter: parent.verticalCenter; spacing: 4
                    BarText { width: parent.width; elide: Text.ElideRight; text: "Hello, " + (Config.options?.account?.name || SystemInfo.displayName); color: "#ffffff"; font.family: BarStyle.displayFont; font.pixelSize: BarStyle.px(28); font.weight: Font.Bold }
                    BarText { text: DateTime.date + (Profiles.active !== "" ? ", " + Profiles.active : ""); color: Qt.rgba(1, 1, 1, 0.85) }
                }
            }
            // the places most changes start from
            Grid {
                id: places
                columns: 4; spacing: 10
                readonly property real each: Math.floor((parent.width - 30) / 4)
                Repeater {
                    model: ["Glass", "Theme and colours", "Wallpaper", "Bar", "Lock screen", "Fingerprint", "Side panels", "Equaliser"]
                    delegate: BarButton {
                        id: sq
                        required property string modelData
                        readonly property var pg: app.pages.find(p => p.name === modelData)
                        tone: "tonal"; width: places.each; height: 92; radius: BarStyle.radiusMedium
                        onTapped: app.page = app.pages.indexOf(pg)
                        BarIcon { x: 16; y: 16; name: sq.pg?.icon ?? "settings"; size: 24; fill: 1; color: BarStyle.accent }
                        BarText { x: 16; anchors { bottom: parent.bottom; bottomMargin: 14 } width: parent.width - 24; elide: Text.ElideRight; text: sq.modelData; font.weight: Font.DemiBold }
                    }
                }
            }
        }
    }
}
