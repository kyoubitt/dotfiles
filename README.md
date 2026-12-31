# Umbra

A full desktop for Arch Linux: glass panels, a dock, a lock screen and a Spotify client, all in the colours of your wallpaper. Change the wallpaper and everything follows, down to the terminal, the browser and the login screen.

It runs on [niri](https://github.com/YaLTeR/niri), a window manager that lines windows up side by side, and is built with [Quickshell](https://quickshell.org).

![Lock screen](docs/lock.jpg)

| | |
| --- | --- |
| ![Weather around the clock](docs/today.jpg) | ![Music and equaliser](docs/music.jpg) |
| ![Left panel](docs/left.jpg) | ![Launcher](docs/launcher.jpg) |
| ![All workspaces](docs/overview.jpg) | ![Alt+Tab](docs/tabs.jpg) |
| ![Settings](docs/settings.jpg) | ![Power menu](docs/power.jpg) |

![Boot menu, boot screen, shutdown screen and login](docs/boot.jpg)

[Install](#install) · [First steps](#first-steps) · [Features](#features) · [Orbit](#orbit-the-spotify-client) · [Boot screen](#boot-screen) · [Problems](#when-something-is-wrong) · [Going back](#going-back) · [Credits](#credits-and-licences)

## Install

You need Arch Linux or a distro based on it, an internet connection, `sudo` and about 6 GB of free space.

```bash
git clone https://github.com/kyoubitt/dotfiles.git ~/.dotfiles-umbra
cd ~/.dotfiles-umbra
./install.sh
```

It asks a few questions at the start and then works by itself, usually for 15 to 30 minutes. When it's done, restart and pick **niri** on the login screen.

**What it changes on your computer**

- It updates your system and installs what is listed in [`packages.txt`](packages.txt), from Arch and the AUR.
- It links its configs into `~/.config`, so keep the folder you cloned. Configs you already had are moved to `~/.config_backup_<date>`, not deleted.
- It installs an SDDM login screen, and asks before it replaces another login manager.
- It leaves your boot menu and boot screen alone. Those are [a separate step](#boot-screen).

If a package fails, only the feature that needs it is missing, and the installer names it at the end. You can run it again at any time:

```bash
./install.sh --update   # repair or update, without questions
./install.sh --yes      # install everything and take every default
./install.sh --themes   # also the extra GTK themes: Colloid Grey, Rose Pine, Osaka
```

## First steps

`Mod` is the Super (Windows) key.

| Keys | |
| --- | --- |
| `Mod+A` | open an app, find a file or setting, do sums, pick emoji |
| `Mod+Return` | terminal |
| `Mod+W` | pick a wallpaper: type to search, arrows to browse, `Ctrl+O` for new ones from the web |
| `Mod+Q` | close the window |
| `Mod+Left`, `Mod+Right` | go to the window beside this one |
| `Mod+1` to `Mod+9` | go to a workspace, with `Shift` take the window along |
| `Mod+Tab` | all workspaces |
| `Alt+Tab` | switch windows |
| `Mod+F` | full screen |
| `Mod+E`, `Mod+B` | files, browser |
| `Mod+V` | clipboard history |
| `Print` | screenshot or recording |
| `Alt+Z` | capture panel: record, Instant Replay, clips |
| `Alt+F10` | save the last moments |
| `Mod+D`, `Mod+N` | left and right panel |
| `Mod+Shift+Q`, `Mod+Shift+E` | lock, power menu |
| `Mod+Shift+Escape` | the most important keys on one page |

**Settings** are in a window of their own: search for "Settings" in the launcher or run `umbra settings`. Change keys in `niri/config.kdl`.

**Weather** finds your place from your network address. You can type in another one in Settings.

**From a terminal**, `umbra` does the same things: `umbra lock`, `umbra wallpaper picture.jpg`, `umbra fingerprint`, `umbra browser librewolf`. `umbra help` lists them all.

## Features

- **Colours from the wallpaper** for the desktop, terminal, GTK and Qt apps, LibreWolf, Firefox and Zen (browsers show new colours the next time they start). The glass comes clear, frosted or dark. More than 300 wallpapers are included.
- **Wallpaper picker** with search, colour filters, ten animated transitions, video wallpapers, and new pictures from Wallhaven and Bing.
- **Bar and dock** with panels for weather by the hour, Wi-Fi, Bluetooth, volume, battery, clipboard and music.
- **Music** with lyrics that follow the song and a ten-band equaliser for all sound.
- **Side panels** with quick buttons, volume per app, wallpapers, screenshots, apps and folders, tasks, messages, a timer and a translator. Move, fold or hide each part.
- **Desktop widgets** you place from the right panel, and can pin there to use them over your windows.
- **Lock screen** with password or fingerprint: your clock on the wallpaper, and behind any key a glass panel with the weather, the computer, your messages and the song. Messages can be hidden in Settings.
- **Screenshots and recording**: drag and it's saved and copied. Draw on pictures, copy the text in them, read QR codes. Cut videos or turn them into GIFs.
- **Alt+Tab** with live pictures of your windows, in a circle, a row or a list.
- **Eclipse**, a file manager with tabs, split view, previews, a terminal and favourites, in the colours of your wallpaper. It is also the window other apps use to choose files. `eclipse -t` runs it in the terminal.
- **Extras you can switch on**: a focus timer that holds back messages, game mode, screen time per app, a wallpaper for each time of day, and your phone through KDE Connect.
- **Touchscreens**: swipe the panels in from the edge, hold for the right-click menu.

## Orbit, the Spotify client

Open it with `Mod+Shift+M`. It has your library, playlists you can edit and sort by dragging, full-screen lyrics, a queue, your stats, a sleep timer and a mini player. Press `?` for all keys.

You need Spotify Premium, and a free Spotify app of your own, which takes a minute to set up:

1. Open [developer.spotify.com/dashboard](https://developer.spotify.com/dashboard) and choose **Create app**.
2. Enter `http://127.0.0.1:8898/callback` as the redirect URI and tick **Web API**.
3. Open Orbit, paste the Client ID and sign in.

To play music, Orbit either controls the Spotify app, which has to be installed, or plays by itself through Spotify's Soloist (`~/.local/bin/soloist`, with its API key in `~/.config/soloist/api-key`). You choose on your profile page in Orbit.

Orbit is not made or approved by Spotify.

## Boot screen

Boot menu, boot screen and shutdown screen can match your wallpaper too. This is separate, because it changes files your computer needs to start:

```bash
umbra-boot preview   # see it in a window, nothing changes
umbra-boot install   # put it in, or renew it after changing the wallpaper
umbra-boot undo      # back to how it was
umbra-boot status
```

It needs mkinitcpio with the `plymouth` hook. The boot menu part is for Limine and is skipped if you use something else. New boot images are checked before they are used, the old files are kept, and boot entries are never changed.

## When something is wrong

```bash
umbra doctor     # checks that everything is there
umbra restart    # restarts the desktop, your windows stay open
umbra log        # shows what went wrong
umbra rebuild    # if window pictures are gone after a Qt update
```

`./install.sh --update` repairs most things. `./reset.sh` puts your Umbra settings aside and installs it fresh.

Still stuck? [Open an issue](https://github.com/kyoubitt/dotfiles/issues) and add what `umbra doctor` says. Look through the text first and take out anything private.

## Going back

There is no uninstaller. To get your old setup back:

1. If you installed the boot screen, run `umbra-boot undo` first.
2. Delete the links that point into `~/.dotfiles-umbra`. This lists them: `find ~/.config ~/.local ~/Pictures -lname "*dotfiles-umbra*"`
3. Move your old files back from `~/.config_backup_<date>`.
4. If you switched to SDDM, turn your old login manager back on, for example `sudo systemctl enable --force gdm`.

## For tinkerers

| Folder | |
| --- | --- |
| `quickshell/umbra/` | the desktop itself. `modules/bars` has the bar, panels and settings, `modules/lockScreen` the lock screen, `modules/music` Orbit |
| `quickshell/plugin/` | the parts in C++: window pictures, Alt+Tab, keys, colours, online wallpapers |
| `apps/eclipse/` | Eclipse, the file manager, in Rust |
| `niri/` | keys, window rules, what starts at login |
| `umbra-shell/config.json` | the settings you start with. Yours are in `~/.config/umbra-shell/config.json` |
| `wallust/`, `matugen/`, `scripts/theme-sync.sh` | colours from the wallpaper, for every app |
| `browser/` | the look of LibreWolf, Firefox and Zen. A browser profile with its own look is left alone |
| `sddm/umbra-login/`, `plymouth/` | login and boot screen |
| `tests/check.sh` | checks scripts, QML, JSON and the niri config. GitHub runs it on every push |

## Credits and licences

Umbra is MIT ([LICENSE](LICENSE)), except for the parts that came from other people. Those keep their own licence:

| Part | From | Licence |
| --- | --- | --- |
| `quickshell/umbra/modules/bars/ilya/` | serpantinum by ilyamiro, ported and changed | [AGPL-3.0](quickshell/umbra/modules/bars/ilya/LICENSE) |
| `quickshell/umbra/modules/lockScreen/serp/` (ported and changed), `modules/bars/FingerReader.qml`, `modules/sessionScreen/` (hold to confirm), `modules/bars/EqSliders.qml`, `EqPresets.qml`, `shaders/eq_lightning.frag`, the sounds in `modules/bars/ilya/assets/sounds/` | [serpantinum](https://github.com/ilyamiro/serpantinum) by ilyamiro | [AGPL-3.0](quickshell/umbra/modules/lockScreen/serp/LICENSE) |
| `sddm/umbra-login/`, the login screen | serpantinum's, made by Darkkal44, changed | [MIT](sddm/umbra-login/LICENSE) |
| `sddm/umbra-login/font/` | [Google Sans](https://github.com/googlefonts/googlesans) and Google Sans Flex, cut down | [OFL-1.1](sddm/umbra-login/font/OFL.txt) |
| `quickshell/umbra/modules/iris/`, `modules/bars/RecordPill.qml` (the buttons of a recording), the shapes of the password on the login screen (`sddm/umbra-login/LetterShape.qml`) and a few services under `quickshell/umbra/` | [iNiR](https://github.com/snowarch/inir) by snowarch, modified | [GPL-3.0](quickshell/umbra/modules/iris/LICENSE), see its [NOTICE](quickshell/umbra/modules/iris/NOTICE) |
| `apps/eclipse/`, the file manager | its authors are named in the licence; fonts and libraries in its [README](apps/eclipse/README.md) | [MIT](apps/eclipse/LICENSE) |
| `cursors/Future-cursors-Black/` | [Future Cursors](https://github.com/yeyushengfan258/Future-cursors) by yeyushengfan258, drawn again in more sizes | [GPL-3.0](cursors/Future-cursors-Black/LICENSE) |
| `fonts/sumi-maple/` | the letters of [Maple Mono](https://github.com/subframe7536/maple-font), everything else from [JetBrains Mono](https://github.com/JetBrains/JetBrainsMono), icons from [Nerd Fonts](https://github.com/ryanoasis/nerd-fonts) | [OFL-1.1](fonts/sumi-maple/OFL.txt) |
| `plymouth/umbra/menu.font`, the letters of the boot menu | drawn from [JetBrains Mono](https://github.com/JetBrains/JetBrainsMono), © 2020 The JetBrains Mono Project Authors | [OFL-1.1](plymouth/OFL.txt) |
| `quickshell/umbra/modules/common/widgets/shapes/` | | [its own](quickshell/umbra/modules/common/widgets/shapes/LICENSE) |

Orbit's icons are from [Lucide](https://lucide.dev) (ISC).

The shell runs as one program, so if you share it whole, the AGPL-3.0 terms apply to it. The wallpapers belong to their artists.
