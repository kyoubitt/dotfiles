# Eclipse

A file manager for one desktop: Niri, clear dark glass and the colours of the wallpaper.

- **Glass that follows Umbra.** Clear, Frosted or Dark, with the same glass colour, corners and motion as the shell. Settings, Appearance has its own choice too.
- **Favourites.** Point at a file or folder and click the heart, or press Ctrl+B for everything selected. See them all from the main menu.
- **Your colours and icons.** It follows `~/.cache/wallust/colors.json` while it runs, and uses your desktop's icon theme with the folders in the wallpaper's colour. Settings has other icon styles.
- **Careful with files.** Delete means trash. Nothing is replaced unless the old file can go to the trash first. It refuses to run as root.
- **Tabs.** Drag them into any order. Right-click one to pin it: pinned tabs stay on the left and come back every time. After closing one, the next × is right under the pointer.
- **Terminal (F4).** Your own shell along the bottom. It goes where Eclipse goes, and `cd` moves Eclipse. Shift+F4 opens your usual terminal instead. There is a button for it at the top right.
- **In a terminal.** `eclipse -t [folder]` is the same Eclipse drawn with text: your pins, favourites, colours, trash and undo, with picture previews in Ghostty and kitty. Press `?` for all keys. In the window, right-click the terminal button.
- **Hidden files.** Ctrl+H, or the eye at the top right, in the window and in the file dialog.
- **Whole file at a click.** Press Space, or click the picture or the code in the information panel (F11), to read a file without opening an app.
- **Your wallpaper's colours everywhere.** Folders, file icons, code and the terminal take them from wallust, and change with the wallpaper while Eclipse is open.
- **Command bar (Ctrl+Shift+P).** Type to find any action, folder, tab or settings page.
- **Set as wallpaper.** Right-click a picture, when Umbra is there.
- **Split view (F3).** Two folders side by side. Drag files across, or use Shift+F5 to copy and Shift+F6 to move. F6 goes to the other side.
- **Information panel (F11).** A big preview, the details, and the first lines of text files.
- **Folder tree (F7).** The sidebar as a tree that follows the open folder.
- **Three views.** Tiles (Ctrl+2), compact (Ctrl+3) and list (Ctrl+1), with a size slider and the free space in the status bar.
- Search, undo, archives, network folders, and a file dialog for other programs.

Settings are in `~/.config/eclipse/settings.json`.

To have your shell end up in the folder where you quit `eclipse -t`, add this to `~/.zshrc` and start it with `s`:

    s() { local f; f=$(mktemp) || return; eclipse -t "$@" --cwd-file "$f"; [ -s "$f" ] && cd -- "$(cat -- "$f")"; rm -f -- "$f" }

## Build

    ./install.sh

That puts it in `~/.local`, with a launcher entry. To make it open folders everywhere: `xdg-mime default eclipse.desktop inode/directory`.

`cargo build --profile quick` builds in seconds while trying things. `tests/run.sh` runs every check in a throwaway home, and `tests/look.sh` takes pictures in a hidden session.

Eclipse asks Niri for the blur of Frosted itself. If Niri blurs every window, leave Eclipse out of that rule: `exclude app-id="^eclipse$"`.

## Licence

MIT, see [LICENSE](LICENSE). The bundled fonts keep their own licences: Adwaita Sans (SIL OFL) and Symbols Nerd Font Mono (MIT). The terminal runs on `alacritty_terminal` (Apache 2.0), the terminal version draws with `ratatui` (MIT). Glyph names come from Material Design Icons (Apache 2.0).

## As the file dialog of other apps

`install.sh` prepares it. To use it on Niri, copy `/usr/share/xdg-desktop-portal/niri-portals.conf` to `~/.config/xdg-desktop-portal/`, add `org.freedesktop.impl.portal.FileChooser=eclipse;gnome;gtk;`, and log in again. Delete that file to go back.
