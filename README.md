# Umbra

My Arch setup: [niri](https://github.com/YaLTeR/niri) with **Umbra**, a minimal [Quickshell](https://quickshell.org) desktop: near-black sheets that grow out of the screen edge, one monospace font, and one accent colour taken from your wallpaper.

![Today: calendar, weather and the clock, open from the bar](docs/today.jpg)

| | |
| --- | --- |
| ![Lock screen](docs/lock.jpg) | ![Launcher](docs/launcher.jpg) |
| ![A message growing out of the bar](docs/notification.jpg) | ![Fingerprint setup in Settings](docs/fingerprint.jpg) |
| ![Music and equalizer](docs/music.jpg) | ![Wallpapers](docs/wallpapers.jpg) |

## What's in it

- **Top bar**: three small tabs. Each one stretches open into its own panel: music on the left, Today (calendar, events, and the weather hour by hour in a ring around the clock: scroll it to change the day) in the middle, Wi-Fi, volume and battery on the right.
- **Bar popups**: volume (drag the level capsule), battery (charge, health, power profile), system (CPU, memory, GPU, disk, network), Wi-Fi and Bluetooth, music with a working 10-band equalizer.
- **Notifications** grow out of the middle tab: hover holds them, scroll flips through them, swipe or middle-click throws them away. Settings > Notifications puts them in a corner instead.
- **Dock, launcher, clipboard, wallpapers, desktop widgets, side panels.**
- **Lock screen**: the clock in a panel from the top edge that stretches down over the login. Unlock with your password or a finger (Settings > Fingerprint). The **power menu** (hold to confirm) and the **SDDM login theme** match, and all three follow the wallpaper.
- **Screenshots**: `Print`, drag, then copy or save. The pen opens the drawing tools.
- **Settings** window for the shell, and **Orbit**, a Spotify client in QML.

## Installing

For Arch and Arch-based distros:

```bash
git clone https://github.com/kyoubitt/dotfiles.git ~/.dotfiles-umbra
cd ~/.dotfiles-umbra
./install.sh
```

Needs an internet connection, sudo and about 6 GB free. It asks two questions at the start and then runs by itself for 15-30 minutes: packages (official and AUR), configs, colours, login screen, services. A package that fails only costs its own feature and is listed at the end. Configs that were there before are moved to `~/.config_backup_<date>`.

```bash
./install.sh --update   # repair or update: only what is missing, no questions
umbra doctor            # check that everything is in place
```

The shell's settings start as a copy of `umbra-shell/config.json` and live in `~/.config/umbra-shell/config.json` afterwards. Switch off "Login screen follows the wallpaper" in Settings to keep the login screen as it is.

## Using it

| Keys | |
| --- | --- |
| `Mod+A` | launcher |
| `Mod+V` | clipboard history |
| `Mod+W` | wallpapers |
| `Print` | screenshot |
| `Mod+D` | left panel: quick settings |
| `Mod+N` | right panel: notifications, timer, notes, tools |
| `Mod+Shift+E` | power menu |
| `Mod+Shift+Q` | lock |
| `Mod+Shift+M` | Orbit |

The same from a terminal: `umbra lock`, `umbra power`, `umbra left`, `umbra wallpaper picture.jpg`, `umbra popup battery`, `umbra restart`. `umbra help` lists them, and `umbra ipc show` everything else.

Settings live in `~/.config/umbra-shell/config.json` and in the Settings window. Weather finds your location from your network address; set `bar.weather.city` (or the Location field in Settings) if that is wrong.

## Equalizer

The music popup's equalizer is `quickshell/umbra/modules/bars/ilya/media/umbra-audio`, a small PipeWire filter-chain (10 bands, balance, mono, swap, and the dynamics modes through the LSP compressor, `sudo pacman -S lsp-plugins`). It starts when you first use it and becomes the default output until stopped (`umbra-audio stop`).

## Orbit (music)

`quickshell/umbra/modules/music/` is a Spotify client written in QML, opened with `Mod+Shift+M` or from the app menu. It needs Spotify Premium and your own free Spotify developer app: put its Client ID in `music.clientId` in `~/.config/umbra-shell/config.json`. Playback goes through Spotify's Soloist player when it is installed (`~/.local/bin/soloist`, API key in `~/.config/soloist/api-key`), or through the Spotify app. Not affiliated with Spotify.

## Where things are

| Folder | |
| --- | --- |
| `quickshell/umbra/` | the shell: `modules/bars` (bar, popups, settings), `modules/lockScreen`, `services` |
| `umbra-shell/config.json` | the default settings |
| `niri/` | window manager: keys, window rules, start-up |
| `wallust/`, `matugen/`, `scripts/theme-sync.sh` | colours from the wallpaper, for every app |
| `sddm/umbra-login/` | the login screen |
| `scripts/umbra` | the `umbra` command |
| `tests/check.sh` | checks scripts, QML, JSON and the niri config; GitHub runs it on every push |

## Credits and licences

This repo is MIT ([LICENSE](LICENSE)), except for the parts that came from other people, which keep their own:

| Part | From | Licence |
| --- | --- | --- |
| `quickshell/umbra/modules/bars/ilya/` | serpantinum by ilyamiro, ported and changed | [AGPL-3.0](quickshell/umbra/modules/bars/ilya/LICENSE) |
| `quickshell/umbra/modules/iris/` and a few services under `quickshell/umbra/` | [iNiR](https://github.com/snowarch/inir) by snowarch, modified | [GPL-3.0](quickshell/umbra/modules/iris/LICENSE), see its [NOTICE](quickshell/umbra/modules/iris/NOTICE) |
| `quickshell/umbra/modules/common/widgets/shapes/` | | [its own](quickshell/umbra/modules/common/widgets/shapes/LICENSE) |
| `sddm/umbra-login/` | Darkkal44's Material You theme, changed | MIT |

The shell runs as one program, so if you share it whole, the AGPL-3.0 terms apply to it. The wallpapers belong to their artists.
