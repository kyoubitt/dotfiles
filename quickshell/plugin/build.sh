#!/usr/bin/env bash
# Builds the parts of the shell written in C++ and puts them into ~/.local/lib/umbra: the plugin (window pictures, the cards of
# Alt+Tab, keys, the most used apps, the wallpaper picker's pictures from the web, the list of recordings, how busy the computer is), umbra-colours (a new palette for every app) and umbra-key (a key from niri to the shell). Usage: build.sh [--if-needed]
# Without them the shell works too, only slower. A new Qt needs a new build.
set -euo pipefail
source="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
work="$HOME/.cache/umbra-plugin" to="$HOME/.local/lib/umbra/Umbra/Windows"
qmake="$(command -v qmake6 || echo /usr/lib/qt6/bin/qmake)"
stamp="$("$qmake" -query QT_VERSION) $(cat "$source"/*.{cpp,h,pro,qrc,qsb} "$source/qmldir" "$source"/colours/* "$source"/key/* | sha256sum | cut -d' ' -f1)"
[[ "${1:-}" != --if-needed || "$(cat "$to/built" 2> /dev/null)" != "$stamp" || ! -s "$to/libumbrawindows.so" || ! -x "$HOME/.local/lib/umbra/umbra-colours" || ! -x "$HOME/.local/lib/umbra/umbra-key" ]] || exit 0
mkdir -p "$work/colours" "$work/key" "$to"
cd "$work"
"$qmake" "$source/plugin.pro"
make -j"$(($(nproc) / 2 + 1))"
# install makes a new file: the running shell keeps the one it has open
install -m 755 Umbra/Windows/libumbrawindows.so "$to/libumbrawindows.so"
install -m 644 "$source/qmldir" "$to/qmldir"
cd "$work/colours"
"$qmake" "$source/colours/colours.pro"
make
install -m 755 umbra-colours "$HOME/.local/lib/umbra/umbra-colours"
cd "$work/key"
"$qmake" "$source/key/key.pro"
make
install -m 755 umbra-key "$HOME/.local/lib/umbra/umbra-key"
echo "$stamp" > "$to/built"
