import QtQuick
// a sign, by its Material Symbols name
Text {
    property string name
    readonly property var codes: ({ check: 0xe668, close: 0xe5cd, warning: 0xf083, error: 0xf8b6, refresh: 0xe5d5, arrow_back: 0xe5c4, arrow_forward: 0xe5c8, article: 0xef42, download: 0xf090, apps: 0xe5c3, style: 0xe41d,
        terminal: 0xeb8e, login: 0xea77, lock: 0xe899, visibility: 0xe8f4, visibility_off: 0xe8f5, folder_open: 0xe2c8, restore: 0xe8ba, tune: 0xe429, wallpaper: 0xe1bc, desktop_windows: 0xe30c, music_note: 0xe405,
        notifications: 0xe7f5, wifi: 0xf065, bluetooth: 0xe1a7, volume: 0xe04d, search: 0xef7a, clipboard: 0xe14f, folder: 0xe2c7, language: 0xea07, settings: 0xe8b8, expand_more: 0xe5cf, wait: 0xe88b, remove: 0xe15b, open: 0xe836, restart: 0xf053 })
    text: codes[name] ? String.fromCharCode(codes[name]) : ""
    color: Look.text; font.family: Look.icons; font.pixelSize: 20
}
