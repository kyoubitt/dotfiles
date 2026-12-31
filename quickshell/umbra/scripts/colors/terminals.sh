#!/usr/bin/env bash
# The terminals' colours, from the palette in use: Ghostty's file, and every terminal that is open. Also after the switch in
# Settings, and when the screen changes, for the size of the text.

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
config="${XDG_CONFIG_HOME:-$HOME/.config}"
settings="$config/umbra-shell/config.json"
colours="${XDG_STATE_HOME:-$HOME/.local/state}/quickshell/user/generated/material_colors.scss"
[[ "$(jq -r .appearance.wallpaperTheming.enableTerminal "$settings" 2> /dev/null)" != false ]] || exit 0
[[ -f "${XDG_CACHE_HOME:-$HOME/.cache}/wallust/colors.json" && -f "$colours" ]] || exit 0

# Ghostty's file. This also tunes the sixteen in $colours, so it comes first.
how=(--image "$(jq -r '.background.wallpaperPath // ""' "$settings" 2> /dev/null)")
if [[ "$(jq -r .appearance.wallpaperTheming.tuneTerminal "$settings" 2> /dev/null)" == false ]]; then how+=(--plain)
# a text size of your own in the config stays
elif ! grep -qs '^ *font-size' "$config"/ghostty/config{,.ghostty}; then
    how+=(--tall "$(niri msg --json focused-output 2> /dev/null | jq '.logical.height // 0' 2> /dev/null || echo 0)")
fi
quick="$HOME/.local/lib/umbra/umbra-colours"
if [[ -x "$quick" ]]; then new="$("$quick" terminal "${how[@]}")"; else new="$(python3 "$here/palette.py" terminal "${how[@]}")"; fi
if [[ -n "$new" ]]; then
    mkdir -p "$config/ghostty" && printf '%s\n' "$new" > "$config/ghostty/colors.new" && mv -f "$config/ghostty/colors.new" "$config/ghostty/colors"
fi

# The open ones are told with the usual escape codes (xterm's ctlseqs, "Operating System Commands"): 4 is one of the sixteen,
# 10 and 11 text and background, 12 and 13 the cursor and the pointer, 17 and 19 what is selected.
declare -A c
while IFS=': ;' read -r name value _; do c[${name#\$}]="$value"; done < "$colours"
say=""
for i in {0..15}; do say+="\e]4;$i;${c[term$i]}\e\\"; done
for i in 10 12 13 17; do say+="\e]$i;${c[term7]}\e\\"; done
for i in 11 19; do say+="\e]$i;${c[term0]}\e\\"; done
for tty in /dev/pts/[0-9]*; do
    # one that is stopped takes nothing: nobody waits for it
    [[ -w "$tty" ]] && timeout 1 bash -c 'printf "$1" > "$2"' _ "$say" "$tty" 2> /dev/null &
done

# Ghostty reads its file again on a signal; only those that listen for it (it would close an older one)
for pid in $(pgrep -u "$UID" -x ghostty); do
    caught="$(awk '/^SigCgt/ { print $2 }' "/proc/$pid/status" 2> /dev/null)"
    [[ -n "$caught" ]] && ((0x$caught & 0x800)) && kill -USR2 "$pid"
done
wait
