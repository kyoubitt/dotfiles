#!/usr/bin/env bash
# Points btop, mpv and the browsers at the colours wallust writes for them. Only where nothing was chosen yet: a btop theme you picked and
# an mpv.conf that already includes something of its own stay as they are. fzf and bat are set in the shell configs.
set -u
CONFIG="${XDG_CONFIG_HOME:-$HOME/.config}"
btop="$CONFIG/btop/btop.conf"
mkdir -p "$CONFIG/btop/themes" "$CONFIG/mpv"
if [[ -f "$btop" ]]; then
  sed -i 's/^color_theme = "Default"$/color_theme = "umbra"/' "$btop"
else
  echo 'color_theme = "umbra"' > "$btop"
fi
mpv="$CONFIG/mpv/mpv.conf"
line='include="~/.cache/wallust/mpv.conf"'
grep -qsxF "$line" "$mpv" || printf '%s\n' "$line" >> "$mpv"
bash "$(dirname "${BASH_SOURCE[0]}")/browser.sh"      # LibreWolf, Firefox and Zen
