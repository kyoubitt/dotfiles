# Umbra

My Arch setup: [niri](https://github.com/YaLTeR/niri) with **Umbra**, a [Quickshell](https://quickshell.org) desktop made of glass, with an eclipse as its sign and every colour taken from your wallpaper.

![Lock screen](docs/lock.jpg)

| | |
| --- | --- |
| ![Weather around the clock](docs/today.jpg) | ![Music and equaliser](docs/music.jpg) |
| ![Left panel](docs/left.jpg) | ![Launcher](docs/launcher.jpg) |
| ![All workspaces](docs/overview.jpg) | ![Alt+Tab](docs/tabs.jpg) |
| ![Settings](docs/settings.jpg) | ![Eclipse, the file manager](docs/files.jpg) |
| ![Power menu](docs/power.jpg) | ![Boot menu, boot screen and login](docs/boot.jpg) |

# DONT EXPECT UPDATES
- I dont use niri, nor arch anymore.

## What's in it

- **Glass** in three looks: Clear, Frosted and Dark. The colours come from the wallpaper, in the shell, the terminal and the apps.
- **Bar and dock**: tabs that grow into panels. Weather hour by hour in a ring around the clock, Wi-Fi, Bluetooth, volume, battery, clipboard, and music with a ten-band equaliser.
- **Side panels** with quick buttons, computer rings, wallpapers, screenshots, tasks, messages and a timer. Move, fold and hide each part.
- **Workspaces and windows**: `Mod+Escape` or `Mod+Tab` opens niri's own overview. Alt+Tab turns the open windows round a circle, with their pictures; a row and a list are there too, in Settings > Extras.
- **Launcher** for apps, files, settings, sums and emoji.
- **Lock screen and power menu**: the same clock as the login screen, over your wallpaper. The power buttons fill with liquid while you hold them. The lock screen is clear glass, shows the song, the weather and how many messages wait, takes a password or a finger, and has seven ways for the desktop to go away. The power menu wants a short hold.
- **LibreWolf, Firefox and Zen**: clear glass, with tabs, menus and new tab page in the wallpaper's colours. A profile with a look of its own is left alone; new colours show the next time it starts.
- **Screenshots and recording**: drag, let go, done: saved and copied. Pens for pictures, copy the text in them, QR codes, pick a colour; countdown, sound, pause, cutting and GIFs for videos.
- **Eclipse**: a file manager of its own, in [its own repo](https://github.com/kyoubitt/eclipse-files). It works without Umbra too.
- **Extras**, each with its own switch: Focus (messages wait, the clock counts down), game mode (starts with a full screen game: no blur, no animations, messages wait), screen time per app, another wallpaper for morning, day, evening and night, and your phone through KDE Connect.
- **Boot to login**: boot menu (Limine) and boot and shutdown screen (Plymouth) as one eclipse over your wallpaper, then the login screen of serpantinum (SDDM) in your wallpaper's colours, light or dark.
- **Touch**: swipe panels in from the edges, hold for the right-click menu.
- **Orbit**, a Spotify client in QML.

## Installing

For Arch and Arch-based distros:

```bash
git clone https://github.com/kyoubitt/dotfiles.git ~/.dotfiles-umbra
cd ~/.dotfiles-umbra
./install.sh
```

Needs an internet connection, sudo and about 6 GB free. It asks up to three questions at the start and then runs by itself for 15-30 minutes: packages (listed in `packages.txt`, official and AUR), configs, colours, login screen, services. A package that fails only costs its own feature and is listed at the end. Configs that were there before are moved to `~/.config_backup_<date>`.

```bash
./install.sh --update   # repair or update: only what is missing, no questions
./install.sh --themes   # also the extra GTK themes: Colloid Grey, Rose Pine, Osaka
umbra doctor            # check that everything is in place
```

The shell's settings start as a copy of `umbra-shell/config.json` and live in `~/.config/umbra-shell/config.json` afterwards. Switch off "Login screen follows the wallpaper" in Settings to keep the login screen as it is.

### Boot screen

The installer leaves the boot screens alone. They have their own command:

```bash
umbra-boot preview   # look at it in a window, nothing is changed
umbra-boot install   # put it in (again, for the pictures of a new wallpaper)
umbra-boot undo      # back to what was there before
umbra-boot status    # none, current or outdated
```

It checks every new boot image before trusting it, puts the old files back when something is off, and never touches a boot entry. It needs mkinitcpio with the `plymouth` hook; the boot menu part is for Limine and is skipped without it.

## Using it

| Keys | |
| --- | --- |
| `Mod+A` | launcher |
| `Mod+V` | clipboard history |
| `Mod+W` | wallpapers |
| `Mod+Escape` | all workspaces |
| `Alt+Tab` | turn through the windows |
| `Mod+E` | files |
| `Mod+B` | browser |
| `Print` | screenshot or recording |
| `Mod+D` | left panel |
| `Mod+N` | right panel |
| `Mod+Shift+E` | power menu |
| `Mod+Shift+Q` | lock |
| `Mod+Shift+M` | Orbit |

The same from a terminal: `umbra lock`, `umbra power`, `umbra left`, `umbra wallpaper picture.jpg`, `umbra popup battery`, `umbra restart`. `umbra help` lists them, and `umbra ipc show` everything else.

Settings live in `~/.config/umbra-shell/config.json` and in the Settings window. Weather finds your location from your network address; set `bar.weather.city` (or the Location field in Settings) if that is wrong.

## Equaliser

`quickshell/umbra/modules/bars/umbra-eq` is a small PipeWire filter: ten bands, left and right balance, mono and swapped sides. It only runs while the equaliser is switched on in the music panel.

## Orbit (music)

`quickshell/umbra/modules/music/` is a Spotify client written in QML, opened with `Mod+Shift+M` or from the app menu. It needs Spotify Premium and your own free Spotify developer app: put its Client ID in `music.clientId` in `~/.config/umbra-shell/config.json`. Playback goes through Spotify's Soloist player when it is installed (`~/.local/bin/soloist`, API key in `~/.config/soloist/api-key`), or through the Spotify app. Not affiliated with Spotify.

## Where things are

| Folder | |
| --- | --- |
| `quickshell/plugin/` | the parts in C++: window pictures, Alt+Tab, keys, colours, most used apps (`umbra rebuild` builds them) |
| `quickshell/umbra/` | the shell: `modules/bars` (bar, popups, settings), `modules/lockScreen`, `services` |
| `umbra-shell/config.json` | the default settings |
| `niri/` | window manager: keys, window rules, start-up |
| `wallust/`, `matugen/`, `scripts/theme-sync.sh` | colours from the wallpaper, for every app |
| `packages.txt` | what the installer installs, and what each package is for |
| `plymouth/`, `local-bin/umbra-boot` | boot menu, boot and shutdown screen |
| `sddm/umbra-login/` | the login screen |
| `browser/` | the look of LibreWolf, Firefox and Zen, copied into its profiles by `scripts/browser.sh` |
| `scripts/umbra` | the `umbra` command |
| `tests/check.sh` | checks scripts, QML, JSON and the niri config; GitHub runs it on every push |
| `tests/colours.py`, `tests/apps.py` | check that the C++ parts give the same results as the Python ones |

## Credits and licences

This repo is MIT ([LICENSE](LICENSE)), except for the parts that came from other people, which keep their own:

| Part | From | Licence |
| --- | --- | --- |
| `quickshell/umbra/modules/bars/ilya/` | serpantinum by ilyamiro, ported and changed | [AGPL-3.0](quickshell/umbra/modules/bars/ilya/LICENSE) |
| `quickshell/umbra/modules/lockScreen/` (layout, sizes and timing), `modules/bars/FingerReader.qml`, `modules/sessionScreen/` (hold to confirm), `modules/bars/EqSliders.qml`, `EqPresets.qml`, `shaders/eq_lightning.frag`, the sounds in `modules/bars/ilya/assets/sounds/` | [serpantinum](https://github.com/ilyamiro/serpantinum) by ilyamiro | AGPL-3.0 |
| `sddm/umbra-login/`, the login screen | serpantinum's, made by Darkkal44, changed | [MIT](sddm/umbra-login/LICENSE) |
| `sddm/umbra-login/font/` | [Google Sans](https://github.com/googlefonts/googlesans) and Google Sans Flex, cut down | [OFL-1.1](sddm/umbra-login/font/OFL.txt) |
| `quickshell/umbra/modules/iris/`, `modules/bars/RecordPill.qml` (the buttons of a recording) the shapes of the password (`LetterShape.qml`) and a few services under `quickshell/umbra/` | [iNiR](https://github.com/snowarch/inir) by snowarch, modified | [GPL-3.0](quickshell/umbra/modules/iris/LICENSE), see its [NOTICE](quickshell/umbra/modules/iris/NOTICE) |
| `cursors/Future-cursors-Black/` | [Future Cursors](https://github.com/yeyushengfan258/Future-cursors) by yeyushengfan258, drawn again in more sizes | [GPL-3.0](cursors/Future-cursors-Black/LICENSE) |
| `fonts/sumi-maple/` | the letters of [Maple Mono](https://github.com/subframe7536/maple-font), everything else from [JetBrains Mono](https://github.com/JetBrains/JetBrainsMono), icons from [Nerd Fonts](https://github.com/ryanoasis/nerd-fonts) | [OFL-1.1](fonts/sumi-maple/OFL.txt) |
| `plymouth/umbra/menu.font`, the letters of the boot menu | drawn from [JetBrains Mono](https://github.com/JetBrains/JetBrainsMono), © 2020 The JetBrains Mono Project Authors | [OFL-1.1](plymouth/OFL.txt) |
| `quickshell/umbra/modules/common/widgets/shapes/` | | [its own](quickshell/umbra/modules/common/widgets/shapes/LICENSE) |

The shell runs as one program, so if you share it whole, the AGPL-3.0 terms apply to it. The wallpapers belong to their artists.
