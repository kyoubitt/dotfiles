# Credits and licences

Umbra is by kyoubitt and is MIT ([LICENSE](LICENSE)), except for the parts below that came from other people. Those keep their own licence. The shell runs as one program, so if you share it whole, the AGPL-3.0 terms apply to it.

## Written for Umbra

Everything not listed further down, and these parts that sit next to borrowed ones:

- `modules/common/`, `services/`, the dock, the desktop cards, notifications, the other sounds and the colour scripts, except for what is listed below
- The bar's panels, the power menu, the settings pages, the wallpaper picker, screenshots and recording, Orbit, the installer and the boot screen
- In `quickshell/umbra/modules/bars/core/`: `Weather.qml`, `ThemeBackend.qml`, `LyricsMatch.js`, `Popups.qml`
- In `quickshell/umbra/modules/lockScreen/panel/`: `LockFace.qml`, `LockNotes.qml`, `LockReader.qml`, `LockStats.qml`, `LockTheme.qml`, `LockWall.qml`, `WeatherCard.qml`, `WeatherIcon.qml`

The files in those two folders are shared under AGPL-3.0, like the rest of the folder. Comments in other files say so when a detail follows someone else's design.

Some parts were written or mostly rewritten for Umbra but follow someone else's design. They are shared under that project's licence, and each file says whose design it is:

| Part | After | Licence |
| --- | --- | --- |
| `modules/bars/EqSliders.qml`, `EqPresets.qml`, `FingerReader.qml`, `modules/lockScreen/panel/LockBoard.qml`, `LockPowerMenu.qml` | serpantinum by ilyamiro | [AGPL-3.0](quickshell/umbra/modules/bars/core/LICENSE) |

## From other people

Paths that start with `modules/` or `services/` are in `quickshell/umbra/`.

| Part | From | Licence |
| --- | --- | --- |
| `assets/sounds/shell/`, 15 of the sounds | [serpantinum](https://github.com/ilyamiro/serpantinum) by ilyamiro, unchanged | [AGPL-3.0](quickshell/umbra/modules/bars/core/LICENSE), see the [NOTICE](quickshell/umbra/modules/bars/core/NOTICE) |
| `modules/bars/core/`, `modules/lockScreen/panel/`, `modules/lockScreen/shaders/`, `modules/launcher/`, `modules/bars/shaders/burst.frag.qsb`, `quickshell/plugin/appuse.cpp` | [serpantinum](https://github.com/ilyamiro/serpantinum) by ilyamiro, ported and changed by kyoubitt | [AGPL-3.0](quickshell/umbra/modules/bars/core/LICENSE), see the [NOTICE](quickshell/umbra/modules/bars/core/NOTICE) |
| `modules/common/functions/fuzzysort.js` | [fuzzysort](https://github.com/farzher/fuzzysort), © 2018 Stephen Kamenar | MIT |
| `sddm/umbra-login/`, the login screen | serpantinum's, made by Darkkal44, changed | [MIT](sddm/umbra-login/LICENSE) |
| `sddm/umbra-login/font/` | [Google Sans](https://github.com/googlefonts/googlesans) and Google Sans Flex, cut down | [OFL-1.1](sddm/umbra-login/font/OFL.txt) |
| `installer/ui/font/icons.ttf` | [Material Symbols](https://github.com/google/material-design-icons) by Google, cut down | [Apache-2.0](installer/ui/font/LICENCE.md) |
| `apps/eclipse/`, the file manager | ilyamiro and the others named in the licence, changed by kyoubitt; fonts and libraries in its [README](apps/eclipse/README.md) | [MIT](apps/eclipse/LICENSE) |
| `cursors/Future-cursors-Black/` | [Future Cursors](https://github.com/yeyushengfan258/Future-cursors) by yeyushengfan258, drawn again in more sizes | [GPL-3.0](cursors/Future-cursors-Black/LICENSE) |
| `fonts/sumi-maple/` | the letters of [Maple Mono](https://github.com/subframe7536/maple-font), everything else from [JetBrains Mono](https://github.com/JetBrains/JetBrainsMono), icons from [Nerd Fonts](https://github.com/ryanoasis/nerd-fonts) | [OFL-1.1](fonts/sumi-maple/OFL.txt) |
| `plymouth/umbra/menu.font`, the letters of the boot menu | drawn from [JetBrains Mono](https://github.com/JetBrains/JetBrainsMono), © 2020 The JetBrains Mono Project Authors | [OFL-1.1](plymouth/OFL.txt) |

Orbit's icons are from [Lucide](https://lucide.dev) ([ISC](quickshell/umbra/modules/music/parts/LUCIDE-LICENSE.txt)). The wallpapers belong to their artists.

Discord's theme is [system24](https://github.com/refact0r/system24) by refact0r, loaded from its own address; Umbra only adds the colours.

Earlier versions of Umbra were based on [iNiR](https://github.com/snowarch/inir) by snowarch (GPL-3.0), and through it on end-4's illogical-impulse. That code has been written anew since. It is still in this repository's history, under its own licence.
