import QtQuick
import qs.modules.common

// Words on the lock screen, the power menu and the login screen: Google Sans, in the shades of ScreenColors.
Text {
    color: ScreenColors.text
    textFormat: Text.PlainText; renderType: Text.NativeRendering       // the usual way of drawing is soft on small letters
    font.family: "Google Sans Flex"; font.pixelSize: 18; font.weight: Font.Medium
}
