#!/usr/bin/env bash
# Builds Umbra Files and puts it in ~/.local/bin. Needs make, a C++ compiler and Qt 6 (qt6-declarative, qt6-multimedia).
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
build="${XDG_CACHE_HOME:-$HOME/.cache}/umbra-files-build"
bin="$HOME/.local/bin" apps="${XDG_DATA_HOME:-$HOME/.local/share}/applications"
qmake="$(command -v qmake6 || echo /usr/lib/qt6/bin/qmake)"
mkdir -p "$build" "$bin" "$apps"
cd "$build"
"$qmake" "$here/files.pro" > /dev/null
make -j"$(nproc)" > make.log 2>&1 || { tail -20 make.log >&2; exit 1; }
# a new file put in place of the old one: a window that is open keeps running
install -m 755 umbra-files "$bin/.umbra-files.new" && mv -f "$bin/.umbra-files.new" "$bin/umbra-files"
sed "s|^Exec=umbra-files|Exec=$bin/umbra-files|" "$here/umbra-files.desktop" > "$apps/umbra-files.desktop"
echo "Umbra Files is in $bin/umbra-files"
