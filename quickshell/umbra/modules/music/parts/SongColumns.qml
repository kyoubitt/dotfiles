import QtQuick

// Where the columns of a song list are. The header and every row read the same ones.
QtObject {
    property real width: 1000
    property bool numbers: true               // room in front for the number and the play arrow
    readonly property real lead: numbers ? 80 : 32
    property bool art: false                   // a cover before the title (not on an album: they are all the same)
    property bool album: true
    property bool date: false
    property bool plays: false                 // how often you played it, where the date would be
    readonly property bool withAlbum: album && width >= 900
    readonly property bool withArtist: width >= (album ? 1250 : 900)      // else the artist stands under the title
    readonly property bool withDate: date && width >= 900
    readonly property bool withPlays: plays && width >= 700
    readonly property real room: width - lead - 32 - 110 - (withDate || withPlays ? 130 : 0)
    readonly property real coverX: lead
    readonly property real titleX: lead + (art ? 60 : 0)
    readonly property real artistX: lead + Math.round(room * (withAlbum ? 0.40 : 0.56))
    readonly property real albumX: lead + Math.round(room * (withArtist ? 0.68 : 0.56))
    readonly property real dateX: lead + room
    readonly property real titleW: (withArtist ? artistX : withAlbum ? albumX : dateX) - titleX - 24
    readonly property real artistW: (withAlbum ? albumX : dateX) - artistX - 24
    readonly property real albumW: dateX - albumX - 24
}
