import QtQuick
import qs.modules.bars

// One desktop card by its name: on the desktop, on the board where they are arranged, and in the side panel.
Loader {
    id: view
    required property string name
    property var screenRef: null
    property bool bare: false               // in the panel: no pane of its own, it stands on the panel's glass
    readonly property var files: ({
        media: "MediaCard", clock: "ClockCard", weather: "WeatherCard", wind: "WindCard", rings: "RingsCard", greeting: "GreetingCard", calendar: "CalendarCard",
        agenda: "AgendaCard", controls: "ControlsCard", date: "DateCard", day: "DayCard", battery: "BatteryCard", uptime: "UptimeCard", worldClock: "WorldClockCard",
        todo: "TodoCard", timer: "TimerCard", notes: "NotesCard", shortcuts: "AppsCard", lyrics: "LyricsCard", visualizer: "WaveCard",
        cookieClock: "CookieClock", pixelClock: "PixelClock", stackedClock: "StackedClock", shape: "ShapeCard"
    })
    source: files[name] ? Qt.resolvedUrl(files[name] + ".qml") : ""     // from this folder, whoever uses it
    property SoftWallpaper wall: null       // on the desktop: what its glass softens
    property point at
    onLoaded: {
        if (item.wall !== undefined) { item.wall = Qt.binding(() => view.wall?.ready ? view.wall : null); item.at = Qt.binding(() => view.at) }
        if (item.bare !== undefined && bare) item.bare = true
        if (item.screenRef !== undefined) item.screenRef = Qt.binding(() => view.screenRef)
    }
    // cards you write in need the keyboard while the pointer is on them
    readonly property bool types: !bare && ["notes", "todo", "shortcuts"].includes(name)
    HoverHandler { enabled: view.types; onHoveredChanged: BarState.deskTyping = hovered }
    TapHandler { enabled: view.types; acceptedDevices: PointerDevice.TouchScreen; gesturePolicy: TapHandler.ReleaseWithinBounds; onPressedChanged: if (pressed) BarState.deskTyping = true }
}
