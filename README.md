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
curl -fsSLO https://raw.githubusercontent.com/kyoubitt/dotfiles/main/setup.sh
bash setup.sh
```

This opens the installer:

![The installer: choosing apps, installing, picking a wallpaper and the end](docs/installer.jpg)

1. It checks your computer, and says how to fix what is in the way.
2. You choose what comes along: Orbit, Eclipse, the extra apps and the app themes.
3. You see what gets installed, which of your configs are moved and how much space it takes. Nothing has been installed yet, except what the window itself needs.
4. While it installs, you pick the glass, the shell, the login screen and a wallpaper.

Installing usually takes 15 to 30 minutes. When it's done, restart and pick **niri** on the login screen. You can stop on the way: start it again and it carries on where it was.

On a desktop it is a normal window. On a text console it fills the screen, for which it gets [cage](https://github.com/cage-kiosk/cage). If the window can't open, it says why and goes on in the terminal. Before the window opens, it downloads at most about 170 MB, mostly Quickshell and Qt, which Umbra needs anyway.

**What it changes on your computer**

- It updates your system and installs what is listed in [`packages.txt`](packages.txt), from Arch and the AUR.
- It links its configs into `~/.config`, so keep the folder you cloned. Configs you already had are moved to `~/.config_backup_<date>`, not deleted.
- It installs an SDDM login screen, and asks before it replaces another login manager.
- It leaves your boot menu and boot screen alone. Those are [a separate step](#boot-screen).

If an extra package fails, only the feature that needs it is missing, and the installer names it at the end.

**In the terminal**

`~/.dotfiles-umbra/setup.sh` opens the installer again, to update or repair. The same works without a window:

```bash
./install.sh            # install, with a few questions at the start
./install.sh --update   # repair or update, without questions
./install.sh --yes      # install everything and take every default
./install.sh --themes   # also the extra GTK themes: Colloid Grey, Rose Pine, Osaka
./install.sh --restore  # put your old configs back, --list only shows them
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
| `Mod+D`, `Mod+N` | left and right panel |
| `Mod+Shift+Q`, `Mod+Shift+E` | lock, power menu |
| `Mod+Shift+Escape` | the most important keys on one page |

**Settings** are in a window of their own: search for "Settings" in the launcher or run `umbra settings`. Change keys in `niri/config.kdl`.

**Weather** finds your place from your network address. You can type in another one in Settings.

**From a terminal**, `umbra` does the same things: `umbra lock`, `umbra wallpaper picture.jpg`, `umbra fingerprint`, `umbra browser librewolf`. `umbra help` lists them all.

## Features

- **Colours from the wallpaper** for the desktop, terminal, GTK and Qt apps, LibreWolf, Firefox and Zen (browsers show new colours the next time they start). The glass comes clear, frosted or dark. 242 wallpapers are included.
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

1. If you installed the boot screen, run `umbra-boot undo` first.
2. Open the installer and choose **Restore my old configs**, or run `./install.sh --restore`. It shows what it puts back before it does anything: your configs, and your old shell and login screen if you want.
3. Log out and in again.

Anything newer that is in the way goes to a new backup. The installed packages stay, and so do links to things you had no config for. This lists those: `find ~/.config ~/.local ~/Pictures -lname "*dotfiles-umbra*"`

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
| `setup.sh`, `installer/` | the installer's window. The work is done by `install.sh`, see its [README](installer/README.md) |
| `tests/check.sh` | checks scripts, QML, JSON and the niri config. GitHub runs it on every push |

## Credits and licences

Umbra is MIT ([LICENSE](LICENSE)), except for the parts that came from other people. Those keep their own licence:

| Part | From | Licence |
| --- | --- | --- |
| `quickshell/umbra/modules/bars/ilya/` | serpantinum by ilyamiro, ported and changed | [AGPL-3.0](quickshell/umbra/modules/bars/ilya/LICENSE) |
| `quickshell/umbra/modules/lockScreen/serp/` (ported and changed), `modules/bars/FingerReader.qml`, `modules/sessionScreen/` (hold to confirm), `modules/bars/EqSliders.qml`, `EqPresets.qml`, `shaders/eq_lightning.frag`, the sounds in `modules/bars/ilya/assets/sounds/` | [serpantinum](https://github.com/ilyamiro/serpantinum) by ilyamiro | [AGPL-3.0](quickshell/umbra/modules/lockScreen/serp/LICENSE) |
| `sddm/umbra-login/`, the login screen | serpantinum's, made by Darkkal44, changed | [MIT](sddm/umbra-login/LICENSE) |
| `installer/ui/font/icons.ttf` | [Material Symbols](https://github.com/google/material-design-icons) by Google, cut down | [Apache-2.0](installer/ui/font/LICENCE.md) |
| `sddm/umbra-login/font/` | [Google Sans](https://github.com/googlefonts/googlesans) and Google Sans Flex, cut down | [OFL-1.1](sddm/umbra-login/font/OFL.txt) |
| `quickshell/umbra/modules/iris/`, `modules/bars/RecordPill.qml` (the buttons of a recording), the shapes of the password on the login screen (`sddm/umbra-login/LetterShape.qml`) and a few services under `quickshell/umbra/` | [iNiR](https://github.com/snowarch/inir) by snowarch, modified | [GPL-3.0](quickshell/umbra/modules/iris/LICENSE), see its [NOTICE](quickshell/umbra/modules/iris/NOTICE) |
| `apps/eclipse/`, the file manager | its authors are named in the licence; fonts and libraries in its [README](apps/eclipse/README.md) | [MIT](apps/eclipse/LICENSE) |
| `cursors/Future-cursors-Black/` | [Future Cursors](https://github.com/yeyushengfan258/Future-cursors) by yeyushengfan258, drawn again in more sizes | [GPL-3.0](cursors/Future-cursors-Black/LICENSE) |
| `fonts/sumi-maple/` | the letters of [Maple Mono](https://github.com/subframe7536/maple-font), everything else from [JetBrains Mono](https://github.com/JetBrains/JetBrainsMono), icons from [Nerd Fonts](https://github.com/ryanoasis/nerd-fonts) | [OFL-1.1](fonts/sumi-maple/OFL.txt) |
| `plymouth/umbra/menu.font`, the letters of the boot menu | drawn from [JetBrains Mono](https://github.com/JetBrains/JetBrainsMono), © 2020 The JetBrains Mono Project Authors | [OFL-1.1](plymouth/OFL.txt) |
| `quickshell/umbra/modules/common/widgets/shapes/` | | [its own](quickshell/umbra/modules/common/widgets/shapes/LICENSE) |

Orbit's icons are from [Lucide](https://lucide.dev) (ISC).

The shell runs as one program, so if you share it whole, the AGPL-3.0 terms apply to it. The wallpapers belong to their artists.
