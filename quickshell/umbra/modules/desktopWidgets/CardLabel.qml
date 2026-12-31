import QtQuick
import qs.modules.bars

// The small words on a desktop card; `lit` ones name the card.
BarText { property bool lit: false; font.pixelSize: BarStyle.px(lit ? 13 : 12); font.weight: Font.Medium; color: lit ? BarStyle.accent : BarStyle.subtext; opacity: lit ? 1 : 0.8 }
